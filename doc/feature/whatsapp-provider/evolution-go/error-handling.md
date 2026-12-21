# Erros HTTP — Evolution Go API

Referência para `ApiClient#error_message` e logs operacionais. Baseado no schema `ErrorResponse` do OpenAPI oficial.

---

## Formato padrão de erro

```json
{
  "success": false,
  "error": {
    "code": "UNAUTHORIZED",
    "message": "Invalid or missing API key"
  },
  "meta": {
    "timestamp": "2024-01-15T10:30:00Z",
    "path": "/send/text",
    "method": "POST"
  }
}
```

**Helper Ruby sugerido:**

```ruby
def error_message(response)
  parsed = response.parsed_response
  parsed.dig('error', 'message') || parsed['message'] || response.body
end
```

---

## Códigos HTTP

| HTTP | Significado típico | Ação Chatwoot |
|------|-------------------|---------------|
| **400** | Body inválido | Validar params antes do send; mostrar erro no wizard |
| **401** | `apikey` ausente ou errada | Distinguir global vs instance token |
| **403** | Permissão insuficiente | Global key em endpoint de instância ou vice-versa |
| **404** | Instância/recurso não encontrado | Recriar instância ou corrigir `instance_id` |
| **500** | Erro interno Go | Retry com backoff; log `meta.path` |

---

## Códigos `error.code` (amostra OpenAPI)

| code | Contexto |
|------|----------|
| `BAD_REQUEST` | Campos obrigatórios faltando |
| `UNAUTHORIZED` | API key inválida |
| `FORBIDDEN` | Key correta mas sem permissão para operação |
| `NOT_FOUND` | Instância, mensagem ou destinatário |
| `INTERNAL_SERVER_ERROR` | Falha servidor |

---

## Erros por endpoint (mensagens documentadas)

### Instance

| Endpoint | 400 message (exemplo) |
|----------|----------------------|
| `POST /instance/create` | Invalid request data. Instance information is required. |
| `POST /instance/connect` | Invalid request data. Instance information is required. |
| `DELETE /instance/delete/{id}` | Invalid request data. Instance ID is required. |

### Send

| Endpoint | 400 message (exemplo) |
|----------|----------------------|
| `POST /send/text` | Invalid request data. Text and recipient information are required. |
| `POST /send/media` | Invalid request data. Media and recipient information are required. |

### Message

| Endpoint | 404 message (exemplo) |
|----------|----------------------|
| `POST /message/markread` | Message not found |
| `POST /message/status` | Message not found |
| `POST /message/react` | Message not found |

---

## Mapeamento UI

| Erro API | Mensagem usuário (en) |
|----------|----------------------|
| 401 create | Invalid global API key |
| 401 send | Invalid instance token — reconnect inbox |
| 404 connect | Instance not found — check name/token |
| 400 send text | Phone number and message text are required |

i18n: [frontend-wizard-spec.md § i18n](./frontend-wizard-spec.md)

---

## Webhook receiver (Chatwoot)

Evolution Go espera **200** rápido. Não retornar 401 após validar — logar e 200 para evitar retry storm (5× / 30s).

### Retry policy (jobs fork)

| Job | Retry |
|-----|-------|
| `WhatsappEventsJob` (Evolution Go) | Sidekiq default — falha real re-enfileira |
| `MediaDownloadJob` | 5 tentativas. Na última, grava `evolution_go_media_failed` se o anexo não existe. O webhook já entra no Sidekiq sem `base64` inline |
| Inbound / `fromMe` echo (Evolution Go) | `MessageDedupLock` **por inbox** (`inbox-{id}-{source_id}`). Lock ocupado no inbound gera `LockAcquisitionError` e o `WhatsappEventsJob` tenta de novo. Lock solto se o contato não foi criado. Lock OSS global por `source_id` **não** vale entre dois canais Go da mesma conta ([decisions.md §38](./decisions.md)) |
| `MarkReadJob` | Até 100 entradas recentes por abertura. Envia lotes de 20 IDs e interrompe no primeiro erro. [Detalhes da marcação de leitura](#marcação-de-leitura) |
| `ContactEnrichmentJob` | Sidekiq default; lock liberado só se adquirido |

`ApiClient`: `follow_redirects: false` — redirect não contorna SSRF guard (ADR §31). `server_ok` falha fechado se o host não resolve e conecta no IP já validado (`PinnedHttpAdapter`), para um DNS que mude entre o check e o socket não apontar para link-local. Paths `/send/*` não são retentados: um 5xx depois que o Go aceitou a mensagem criaria uma segunda cópia. O agente reenvia pela bolha com falha. `GET` de status continua com uma retentativa.

| Resposta CW | Efeito |
|-------------|--------|
| 200 | OK — sem retry |
| 4xx/5xx | Go retenta até 5 vezes |

### Recibos recebidos e ecos

O webhook `RECEIPT` ou `READ_RECEIPT` atualiza cada ID distinto do lote na própria caixa. A classificação da conversa usa o campo `Chat` antes da resolução de números alternativos. Uma leitura própria (`readself` ou `read-self`) não promove a mensagem a lida pelo destinatário.

- Se a mensagem existe, o recibo pode avançar seu estado mesmo que a caixa tenha passado a ignorar grupos ou publicações do Status. Uma entrega atrasada preserva a leitura já confirmada.
- Sem mensagem correspondente, `ignore_groups` e `ignore_status` evitam agendamentos para os tipos ignorados. Recibos privados, inclusive de endereços `@lid`, e conversas habilitadas mantêm até seis tentativas com intervalo programado de cinco segundos. O job reavalia as preferências ao repetir a busca. Jobs antigos sem indicação do tipo de conversa continuam elegíveis.
- O evento `event.evolution_go` do ActiveSupport permite contar ocorrências por canal, evento e motivo. Os diagnósticos de recibos podem incluir tipo de conversa, estado e tentativa. Os campos dessas métricas excluem o ID da mensagem, o endereço e o conteúdo.
- Filtros esperados (`group_ignored`, `status_ignored`, `read_self`, `echo_ignored`) e ecos duplicados (`duplicate`) usam `DEBUG`. Acompanhe as buscas por `deferred`, `retry` e `resolved`. O aviso `message_not_found` indica que a busca esgotou as tentativas. Verifique o tráfego e os envios da caixa antes de concluir que houve perda de mensagem. Payloads inesperados continuam gerando aviso.

Para pares históricos com o mesmo ID, veja a [seleção do registro original](decisions.md#38-dedup-lock-por-inbox-27ago2026). A correção preserva os dois registros e seus anexos. Uma eventual limpeza exige análise separada dos vínculos.

### Marcação de leitura

O `MarkReadJob` chama `POST /message/markread` na fila `default`. O cliente HTTP e o job não repetem automaticamente a chamada em caso de erro. A [seleção das mensagens](provider-config-mapping.md#marcação-de-leitura-no-whatsapp) ocorre antes do enfileiramento.

- O Redis reserva cada ID por 15 minutos com `SET NX`, por canal e instância, compartilhando a reserva entre abertura e resposta. Um job atrasado ignora as reservas expiradas ou substituídas. Jobs antigos sem reserva tentam obtê-la ao executar.
- Cada lote aceito por HTTP 2xx permanece registrado por 24 horas. Esse registro indica aceite da API. Ele não confirma leitura no aparelho nem modifica `Message.status`, o tratamento de `readself` ou as contagens do painel.
- Se o enfileiramento falhar, a reserva é liberada. Se o HTTP falhar, o job libera os IDs do lote com falha e os ainda não enviados. Uma nova ação elegível pode selecioná-los novamente. Uma simples consulta sem mudança de leitura não faz reenvio.
- Atingir o limite é esperado. Falhas registram o canal ou a conversa e o status HTTP ou a classe da exceção, sem incluir telefone, IDs de mensagens ou corpo da resposta.
