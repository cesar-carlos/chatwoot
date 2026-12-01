# Sincronização upstream — novembro de 2026

## Escopo e referências

- Base do fork: `origin/main` em `b213933677bde482423bc02d371c5c28e14dee97`.
- Upstream integrado: `upstream/develop` em `06e6bf2bd041ae6e2fa5236b1c87d8ce349c92a0`, versão 4.20.2 com a correção posterior de serialização de mensagens assinadas/criptografadas.
- `origin/develop` sincronizado por fast-forward para a mesma referência oficial. Nenhuma customização foi publicada nessa branch.
- Integração local: `codex/sync-develop-4.20.2`, worktree `local/sync-develop-4.20.2`.
- As alterações locais anteriores de Evolution Go e das rules foram preservadas nos commits `5a320e972` e `fbd8f425a` antes do merge. Os worktrees originais permanecem separados.
- Esta atividade não atualiza a `main`, não implanta serviços e não executa migrações em produção.

Atualização de estado em 29/nov/2026: a integração foi posteriormente incorporada e publicada na `main` do fork, em `cc67d6c8cf4b0aa8d9162570c4a78b306f01fa4d`. A restrição acima descreve a atividade original de sincronização. A produção continua em `b213933677`; o plano abaixo ainda não foi executado.

Atualização de estado em 1/dez/2026: a regra de cinco interações citada neste plano foi integrada à `main` em `b362bbe76` e entrou na produção de 30/nov/2026. O contrato vigente em produção continua sendo 5 mensagens humanas. A revisão posterior (mínimo 3 mensagens do agente) está em `codex/service-session-min-three` e não faz parte deste plano.

## Dependências e ambiente

Ruby 3.4.13 e Rails 8.0.5.2 acompanham o upstream. Manifestos e lockfiles mantêm as dependências do fork, incluindo `phonelib`, `rack-mini-profiler >= 3.3.1` e `@wavoip/wavoip-api` 2.7.0. A instalação usa Bundler e `pnpm install --frozen-lockfile`.

Os testes rodam no WSL 2, em uma cópia Linux independente, com PostgreSQL e Redis locais via Docker. O banco principal da suíte é `chatwoot_sync_4202_test`; o ensaio de upgrade usa `chatwoot_sync_4202_upgrade_v2_test`, criado a partir do schema anterior e somente dados fictícios. Os jobs das migrações permanecem no adaptador de testes. Nenhuma credencial ou banco de produção é necessário.

## Decisões de compatibilidade

| Área | Decisão |
|---|---|
| Evolution Go | Preservados editor/API interativos, enquetes e webhooks EG-1–EG-3. O hook de janela de mensagens passa a ser carregado pela classe base, garantindo a sessão ilimitada dos gateways e a restrição dos canais apenas de voz. |
| Atendimento | Mantidos busca na conversa, permissões do fork, resposta citada e editor interativo junto às novas opções de tradução e Copilot. O retry reutiliza a trava do upstream para impedir reenvios duplicados e preservar metadados. |
| Wavoip | Mantidos SDK, mute, estado e política de audiência/timeout próprios. Os novos jobs de roteamento Meta/Twilio não são aplicados ao Wavoip. |
| Chamadas Meta | Preservado o fluxo de aceite do fork com validação dentro da trava e confirmação do provider antes da mudança local. Adicionado o novo metadado `agent_client`. |
| Copilot/Captain | O antigo `ChatService` foi substituído por turns e sugestões. Credenciais próprias continuam sem débito de créditos; a verificação em jobs mantém a exigência de Captain habilitado. Removidas referências ao fluxo V1 retirado pelo upstream. |
| ActionCable | O filtro de permissões recebe o novo argumento `widget:` e preserva a separação entre payloads dos agentes e do cliente. |
| Feature flags | `branded_email_templates` conserva seu bit existente. Novas flags são acrescentadas após as antigas. A migração de Data Import atualiza também o armazenamento JSONB do fork. |
| Automações | Durações continuam armazenadas em segundos, com o novo comportamento de edição sem alteração involuntária ao perder foco. |
| PWA | As chaves de ícones são mantidas; o comentário `FORK:` foi retirado do literal `%w`, evitando registrá-lo como chave de configuração. |
| Workflows | Enum compatível com Rails 8; exclusão de conta remove regras e execuções antes de excluir o registro com chaves estrangeiras. |
| Transcrição | Preservado o acionamento manual do fork. |

Os marcadores removidos na revisão correspondem à migração do antigo Copilot, a comentários reescritos sem retirada de comportamento e a proteções agora atendidas pelo upstream (contato ausente e metadados de retry). O inventário deve ser gerado com `bin/fork-inventory`; comparar somente sua contagem não comprova preservação funcional.

## Contratos operacionais

- WhatsApp Cloud mantém a validação de assinatura/app secret do upstream. As fixtures que simulam esse provider precisam fornecer `app_secret`; o webhook autenticado do Evolution Go permanece separado.
- A correção EG-3 continua dependendo de F-034 no repositório Evolution Go. Este merge não publica nem substitui o binário Go; ver [status do provider](../feature/whatsapp-provider/evolution-go/status.md).
- As migrações upstream incluem índices concorrentes, alteração do armazenamento de embeddings e jobs de manutenção. O ensaio local comprova execução com dados fictícios, não o tempo de bloqueio ou processamento de uma base de produção.
- Uma implantação futura requer autorização própria e revisão dos recursos reais, backup, migrações e jobs. Não executar os scripts de produção para repetir estes testes.

## Validação

| Verificação | Resultado |
|---|---|
| RSpec `spec/custom` | 1.623 exemplos, zero falhas |
| RSpec upstream afetado | 765 exemplos, zero falhas: chamadas, Copilot, webhooks, ActionCable, conta, CSAT, permissões e Linear |
| Vitest: customizações e componentes afetados | 667 testes em 89 arquivos, zero falhas |
| Vitest: `DurationInput` | 6 testes, zero falhas |
| RuboCop | 108 arquivos, nenhuma infração |
| ESLint | 61 arquivos, nenhuma infração |
| Instalação e carregamento | Bundler satisfeito, lockfile pnpm instalado sem alterações, `rails zeitwerk:check` aprovado |
| Build Vite | Concluído; assets gerados apenas na cópia Linux local |
| Migrações | Schema anterior atualizado em banco exclusivo, preservando marca, configuração Evolution Go e workflow |
| Inventário | 748 marcadores `FORK:`, com identidades e comportamentos revisados |
| Correspondência do código | Zero divergências entre os arquivos da integração e a cópia Linux testada, desconsiderando CRLF/LF; documentação de resultados atualizada depois |

Total final: **2.388 exemplos backend e 673 testes frontend aprovados**. `git diff --check` não encontrou problemas e não restaram conflitos de merge. Os testes de integrações usam mocks/fixtures, com conexões HTTP externas bloqueadas pelo WebMock. Não substituem homologação real de WhatsApp/Meta/Wavoip.

O build ainda informa chunks grandes, incluindo o conjunto de ícones do dashboard, e uma base Browserslist antiga; não impediram compilação nem exigiram alteração adicional de dependências para compatibilidade.

O teste de timeout do push Android teve uma falha intermitente ao medir também criação de fixture e espera de observação. A medição passou a usar relógio monotônico somente sobre a operação, mantendo o orçamento efetivo de 0,8 segundo e a verificação de que o envio lento foi cancelado. O timeout do serviço não foi alterado.

## Plano de atualização da produção — 29/nov/2026

**Estado: planejamento, sem deploy, backup novo, migrações ou reinício de serviços.** Inspeção por SSH e consultas SQL em transações somente leitura. O fetch de `origin/main` aconteceu apenas na máquina de desenvolvimento. Não foram exportadas credenciais nem dados de clientes.

### Alvo e limites

- Origem: Chatwoot 4.19.1, commit `b213933677bde482423bc02d371c5c28e14dee97`.
- Destino fixado: `origin/main`, commit `cc67d6c8cf4b0aa8d9162570c4a78b306f01fa4d`, versão 4.20.2 com o merge upstream descrito acima. Conferir novamente a referência antes da autorização; não implantar uma `main` móvel sem revisar o novo diff.
- A regra de cinco interações está em `codex/service-session-qualification`, não nesta `main`. Este plano não a inclui. Sua inclusão exige integração e revisão do novo alvo antes do deploy. Ver a atualização de 1/dez/2026 no topo: essa regra já foi integrada depois; o mínimo 3 ainda não.
- Preservar o overlay `custom/`, Enterprise, marca, feature flags, permissões, Wavoip, workflows, relatórios e integração Evolution Go presentes no commit do fork. Não instalar a imagem oficial ou substituir pelo código upstream puro.
- Manter a topologia atual neste upgrade: Chatwoot nativo, PM2, RVM, PostgreSQL e Redis locais. Migração para Docker, troca do usuário `root` e atualização do Evolution Go são trabalhos separados.

### Inventário confirmado

| Recurso | Estado observado |
|---|---|
| Host | `hostinger_prod`, `srv815734`, Ubuntu 24.04 |
| Repositório principal | `/root/chatwoot`, branch `main` em `b213933677`, sem alterações reportadas |
| Código em execução | `/root/chatwoot/.codex/releases/b213933677`, HEAD destacado; somente `.git_sha` modificado no status |
| Gerenciador | PM2, `chatwoot-web` e `chatwoot-worker`; serviço `pm2-root` ativo |
| Inicialização | Bash carrega `/usr/share/rvm/scripts/rvm`; web usa `bundle exec rails server`; worker usa `dotenv bundle exec sidekiq` |
| Runtime atual/alvo | Ruby 3.4.4 → 3.4.13; alvo Rails 8.0.5.2, Node 24.x, pnpm 10.2.0 |
| Ruby instalado | RVM lista 3.3.3 e 3.4.4; 3.4.13 não encontrado; rbenv não encontrado no caminho consultado |
| Configuração | `.env` da release aponta para `/root/chatwoot/.env`; modo observado 0664 |
| Anexos | `storage` da release aponta para `/root/chatwoot/storage`, serviço Active Storage `local` |
| Banco | `chatwoot_production`, PostgreSQL 16, aproximadamente 1.717 MB; pgvector 0.6.0 |
| Volume estimado | `pg_stat_user_tables`: 1.000.527 mensagens, 13.583 conversas, 265.449 eventos, 167.636 blobs e 253 chamadas; estimativas, não contagens exatas |
| Maiores tabelas consultadas | `messages`: 1.244 MB; `reporting_events`: 163 MB, incluindo índices |
| Redis | localhost:6379; DBs 0 e 1 presentes; último RDB reportado como bem-sucedido; AOF desabilitado |
| Saúde | HTTPS 200; `/api`: versão 4.19.1, `queue_services=ok`, `data_services=ok` |
| Proxy | Nginx para 127.0.0.1:3000; `chat` e `dev-chat` compartilham a aplicação; WebSocket e `underscores_in_headers` configurados |
| Recursos | Aproximadamente 71 GB livres; swap quase cheia, sem swap-in/out nos dois intervalos amostrados |
| Backup existente | `.codex/backups/deploy-b213933677/`: dump de 185.898.452 bytes e `dump.pm2`, de 06/nov; restauração e anexos não comprovados |
| Evolution Go | Container separado, imagem `sha256:97d0c1209c7dc5d2d3fedd5cf61d117d2abfbbf7125e65ad79f50df124edc265`; label revision `0a998ba28d0b0db7e9af4121dadf9b85c44a076d` |

O checkout Go no host está em `98bcc1f5aa53078cfb176d437efd971b8e3b4527`, diferente da revisão declarada na imagem. A presença de um commit no checkout não comprova o binário em execução. O suporte F-034/EG-3 da imagem precisa ser verificado antes de prometer votos em milissegundos.

Na amostra Redis DB 0: fila `default` vazia, conjunto `retry` vazio, um job agendado `SidekiqAlive::Worker` e 7.727 jobs no conjunto `dead`. Nos 100 últimos membros consultados: 99 `Notification::PushNotificationJob` e um `SendReplyJob`; classes de erro: 81 `MultiJson::ParseError`, 18 `Notification::FcmService::TokenUnavailable` e um `NoMethodError`. Não houve leitura dos argumentos nem reexecução. São ocorrências anteriores ao upgrade e não podem ser tratadas como regressões novas. Confirmar o mapeamento Redis de todos os consumidores antes de qualquer restauração.

O tamanho físico dos anexos permanece pendente: a consulta `du` demorou mais de dois minutos e foi encerrada para limitar I/O. Não dimensionar backup ou duração da janela apenas pelo tamanho do banco.

### Riscos e incompatibilidades que mudam o procedimento

1. **Não executar `doc/scripts/production/deploy.sh` diretamente.** Ele presume `/home/chatwoot/chatwoot`, rbenv e serviços systemd `chatwoot-puma`/`chatwoot-sidekiq`; também faz reset da branch, migra antes do build e não oferece backup coordenado. Não corresponde ao deploy efetivo por releases/PM2/RVM.
2. **Nova versão de Ruby:** instalar 3.4.13 lado a lado e preservar 3.4.4. Os comandos PM2 atuais apenas carregam RVM; a configuração candidata deve selecionar explicitamente o Ruby correto e comprovar o executável dos processos. Não alterar o Ruby padrão global ou as gems da release antiga. As rules locais prescrevem rbenv, mas o host usa RVM: documentar essa exceção operacional no futuro runbook antes de executar comandos Ruby; não simular `rbenv init` num host sem rbenv.
3. **23 migrações novas:** os respectivos IDs não aparecem na lista `schema_migrations` inspecionada. Recalcular o conjunto pendente completo na janela, não apenas comparar a maior versão: existem migrações novas com datas anteriores à última já aplicada.
4. **Índices concorrentes:** tabelas de mensagens, conversas, eventos, contact inboxes e importações podem gerar I/O/WAL e esperar transações antigas. Verificar índices inválidos, espaço, locks e timeout em ensaio; o sucesso com fixtures não estima duração em produção. Falhas não transacionais podem deixar estado parcial; não repetir comandos cegamente.
5. **Dados sem reversão automática:** Data Import altera defaults/flags/metadados; migrações de Captain substituem modelos e removem configurações antigas de Copilot, com `down` vazio. Um `db:rollback` não restaura esses valores.
6. **Embeddings:** altera storage para PLAIN e remove índice; o ALTER solicita lock exclusivo com timeout local de 5 segundos. A estatística consultada tem zero linhas vivas estimadas nessa tabela, mas isso não dispensa a checagem real no ensaio.
7. **Job tardio:** se Enterprise estiver ativo, a migração de gravações agenda `Migration::MoveWhatsappCallRecordingsToCallsJob` para uma hora depois. Ele muda referências de anexos e pode agendar transcrição. O risco de rollback continua depois do primeiro HTTP 200.
8. **Backfills separados:** existem jobs para `last_message_at` e embeddings, sem chamada encontrada no conjunto de migrações revisado. Validar ordenação de conversas históricas e necessidade desses jobs no ensaio; não executá-los automaticamente por suposição.
9. **Evolution Go:** o Chatwoot alvo inclui alterações de editor/API, respostas Native Flow e votos. Manter URLs, tokens, chaves, subscriptions e IDs de instâncias; confirmar o contrato da imagem atual, especialmente F-034. Não recriar canais, instâncias ou sessões WhatsApp.
10. **Segredos e filas:** preservar SECRET_KEY_BASE, chaves Active Record Encryption, credenciais Rails quando usadas, VAPID, credenciais dos providers e configurações do banco. Permissões da cópia de backup devem ser restritas; o modo 0664 observado no `.env` merece correção planejada, sem mudar usuário/topologia neste upgrade.

### Fase 1 — preparação e ensaio, após autorização específica

1. Definir responsável pela decisão de continuar/reverter, janela, indisponibilidade aceitável, destino externo criptografado dos backups e retenção. Medir backup, restauração, build e migrações no ensaio para estabelecer RTO; ainda não há duração comprovada.
2. Preparar release imutável de `cc67d6c8c`, preservando release anterior e registrando hashes. Não fazer `git pull/reset` na release em uso. Comparar alterações locais com o fork; a diferença de `.git_sha` deve ser explicada antes da troca.
3. Preparar Ruby/gems e assets com versões fixadas, lockfiles intactos (`bundle` em modo frozen/deployment e `pnpm install --frozen-lockfile`). Preferir build isolado com a mesma plataforma; se for no host, limitar recursos e não conectar o build ao banco/Redis/provedores de produção. O hook `ecosystem.config.cjs` exige storage persistente e fixa um caminho Node: conferir que esse binário existe.
4. Restaurar uma cópia recente em homologação privada e segregada, com acesso restrito e expiração. Bloquear saída para WhatsApp, Evolution Go real, SMTP, push, Wavoip, webhooks e outros provedores; usar Redis, banco, storage, domínio e portas exclusivos. `dev-chat` atual NÃO serve para isso. Substituir credenciais de integração por fixtures; disponibilizar chaves de descriptografia estritamente necessárias por canal seguro, sem reutilizar endpoints ou credenciais de acesso da produção.
5. Ensaiar as 23 migrações e jobs de manutenção no clone, verificar schema/índices válidos, contagens e referências de anexos, configurações de marca/flags/permissões e contratos do fork. Comparar tempos e recursos. Testar também a restauração completa da versão anterior.
6. Revalidar suítes focadas do fork/Evolution Go, build e inventário de marcadores no SHA escolhido. A evidência anterior de 2.388 exemplos backend e 673 testes frontend pertence ao merge, não a este planejamento nem a uma homologação real.
7. Validar em ambiente controlado a estratégia de retenção/reentrega de webhooks durante a indisponibilidade. Um HTTP 503 só é aceitável se retry durável, prazo e replay do provider estiverem comprovados. Se não estiverem, definir e ensaiar captura durável de eventos antes de permitir a parada. Não responder 200 descartando eventos; não supor que bloquear a interface interrompe ingressos de mensagens.

### Fase 2 — backup consistente e ponto de retorno

Preparar uma cópia inicial dos anexos antes da janela para reduzir o delta final. Essa cópia não é ainda o ponto de restauração consistente.

Na janela autorizada:

1. Colocar somente o Chatwoot em manutenção, cobrindo interface, APIs, ambos os hosts e todos os ingressos. Ativar o mecanismo de retenção de eventos previamente ensaiado. Manter Evolution Go pareado e os demais serviços do VPS funcionando.
2. Impedir novas requisições com escrita, aguardar requisições e jobs ativos terminarem, colocar Sidekiq em quiet e pará-lo de forma graciosa. Pausar também schedulers/integradores que escrevam diretamente. Confirmar ausência de writers e de transações ativas do Chatwoot. Não usar `restart all`, `docker compose down`, `FLUSHALL` ou limpeza de filas.
3. Produzir dump PostgreSQL 16 em formato custom (`pg_dump -Fc`) do banco inteiro, com schema, dados e `schema_migrations`. Inventariar roles/grants/extensões necessários sem sobrescrever outros bancos/roles na restauração. Não copiar o diretório PGDATA de um PostgreSQL ativo como se fosse backup consistente.
4. Finalizar o backup de `/root/chatwoot/storage` com permissões e manifesto de integridade. Não copiar só o symlink da release. Incluir assets/branding mantidos fora do Git, se encontrados na auditoria prévia.
5. Salvar configuração e executáveis necessários ao rollback: `.env`, arquivos de credenciais/chaves em uso, configuração PM2 e dump existente, Nginx/includes, configuração do runtime, SHA da release, assets antigos, configuração Redis e mapeamento de consumidores. Arquivos sensíveis criptografados e fora do Git/logs.
6. Capturar o estado Redis correspondente ao mesmo intervalo sem writers: filas, retries, scheduled/dead e demais chaves necessárias do Chatwoot. O RDB antigo automático não prova consistência com o novo dump PostgreSQL. Mapear DBs 0/1 e todos os consumidores antes; se compartilhado, ensaiar restauração seletiva ou numa instância dedicada, nunca restaurar globalmente por cima de aplicações alheias. Não apagar os 7.727 jobs mortos.
7. Gerar checksums, validar catálogo com `pg_restore --list`, copiar o conjunto criptografado para fora do VPS e confirmar integridade. A validação do catálogo não substitui a restauração ensaiada de banco + anexos + filas. O backup de 06/nov não substitui esse conjunto.
8. Registrar o instante do corte e início da retenção de eventos. Este é o ponto de retorno coordenado; RPO zero durante a janela depende da retenção/reentrega comprovada e da ausência de escritas fora do controle.

Não criar snapshot do VPS como única estratégia: ele inclui serviços independentes e sua reversão poderia desfazer dados de Evolution Go, n8n e outras aplicações. Se usado como camada adicional, verificar consistência, escopo, custo e autorização separadamente.

### Fase 3 — migração e ativação da release candidata

1. Confirmar backup íntegro, espaço livre suficiente para anexos, dump, nova release, índices e WAL; candidato já compilado e plano de recuperação ensaiado. Se faltar uma condição, abortar antes de migrar.
2. Com web/workers antigos parados, vincular a nova release à configuração preservada e ao storage compartilhado correto. Não compartilhar `tmp`, gems ou assets mutáveis entre releases. Manter o Node/Ruby antigo acessível para rollback.
3. Rodar migrações uma única vez sob o Ruby 3.4.13 da candidata, com logs e monitoramento de locks/I/O. Confirmar os efeitos de cada migração e jobs enfileirados. Não usar `db:reset`, `db:schema:load` ou seeds em produção.
4. Validar catálogo de features e carregamento da aplicação pelo procedimento previamente ensaiado, sem aplicar comandos de habilitação em massa. Conferir que branding, configurações de inbox e chaves criptografadas continuam legíveis.
5. Atualizar somente os dois processos Chatwoot no PM2 para o caminho e runtime candidatos, inicialmente sob manutenção. Confirmar cwd/executável reais; um restart com o mesmo nome pode manter argumentos antigos. Não usar `pm2 resurrect` do dump inteiro nem `pm2 restart all`, pois o daemon é compartilhado.
6. Fazer smoke checks locais com o worker ainda controlado. Então iniciar processamento da candidata e validar jobs, preservando o mecanismo de retenção até a decisão de liberar. A ativação do worker pode causar efeitos externos: registrar esse ponto e evitar disparos sintéticos para clientes reais.
7. Após aceite, salvar o estado PM2 correto, retirar manutenção e liberar/reprocessar eventos retidos com deduplicação. Acompanhar backlog, falhas e ordenação. Não prometer reversão sem perda depois de liberar novas escritas.

### Critérios de aceite

- `/api` informa 4.20.2 e serviços `ok`; HTTPS, login, WebSocket, assets/PWA e assinatura de sessão funcionam.
- Zero migrações pendentes esperadas; índices válidos; sem novos erros de schema, descriptografia, boot ou conexão; logs das migrações sem falhas de dados silenciosas.
- Contas, usuários, contatos, conversas, mensagens, inboxes e arquivos preservados; comparar contagens exatas e amostras previamente definidas no corte, ajustando diferenças legítimas de migração/replay.
- Marca, permissões, relatórios atuais, workflows, funcionalidades Enterprise e Wavoip do fork mantidos. Não validar a regra de cinco interações como requisito desta main (na data deste plano; ver atualização de 1/dez/2026).
- Evolution Go: health, recebimento e envio de texto/anexo/citação, echo/dedup, leitura, digitando e respostas interativas numa inbox/contato de teste autorizado. Para enquetes, confirmar também a dependência F-034 da imagem antes de declarar EG-3 homologado. Não chamar logout/pair nem recriar instâncias.
- Comparar taxas de falha com a linha de base; registrar separadamente os jobs mortos antigos, sem retry em massa.
- Monitorar durante a liberação e por pelo menos uma hora, incluindo o job tardio de gravações quando aplicável; acompanhar novamente no dia seguinte. Não iniciar backfills pesados não ensaiados durante o aceite.

### Rollback

| Momento da falha | Procedimento planejado |
|---|---|
| Antes de qualquer migração/escrita da candidata | Reativar somente os processos antigos com a release/Ruby preservados, validar saúde e liberar ingressos retidos. Não restaurar o banco desnecessariamente. |
| Após migrações, com ingressos ainda retidos | Manter manutenção; parar web e worker candidatos; preservar diagnóstico e estado pós-falha. Restaurar o conjunto pré-upgrade coordenado (banco, anexos e Redis do Chatwoot) em destinos isolados, validar e apontar somente o Chatwoot para eles. Reativar release antiga e reentregar eventos retidos com deduplicação. Não executar `db:rollback` em lote como substituto do restore. |
| Após liberar atendimento ou jobs com efeitos externos | Voltar à manutenção e reter novos ingressos; preservar imediatamente banco, storage e filas pós-upgrade. Retornar somente o código exige compatibilidade comprovada do schema/dados/jobs com 4.19.1. Se não houver, preparar reconciliação/replay das novas mensagens e alterações antes de restaurar o conjunto antigo. Não sobrescrever silenciosamente o período posterior ao backup nem reenviar mensagens já entregues. |

Restaurar preferencialmente num banco e diretório novos, preservando os originais para investigação. O storage antigo e a cópia restaurada devem corresponder ao banco escolhido; não purgar anexos automaticamente. Reapontar `.env`/symlinks e processos somente após validação. Nunca restaurar todo o Redis, cluster PostgreSQL ou VPS para recuperar apenas o Chatwoot sem avaliar os demais consumidores.

Falhas que interrompem o avanço: backup/restauração sem validação, retenção de webhooks não comprovada, migração com falha/lock persistente, perda de referências de anexos, segredo ilegível, erro de autorização/branding crítico, envio/recebimento Evolution Go quebrado, jobs novos incompatíveis ou recursos insuficientes. O prazo máximo de espera e o limite para rollback devem vir dos tempos medidos no ensaio, não de uma estimativa arbitrária.

### Pendências antes de autorizar o deploy

- [ ] Aprovar SHA alvo e confirmar que a regra de cinco interações permanece fora do escopo (na data deste plano; ver atualização de 1/dez/2026).
- [ ] Medir anexos/backup/restauração e definir destino externo, retenção, janela e RTO.
- [ ] Ensaiar restauração coordenada e migrações em clone privado com saídas bloqueadas.
- [ ] Confirmar todos os consumidores Redis e procedimento seletivo de recuperação.
- [ ] Validar retenção/retry/replay de webhooks e contrato da imagem Evolution Go, incluindo F-034.
- [ ] Preparar Ruby 3.4.13 e configuração PM2 candidata com seleção explícita de runtime, preservando a anterior.
- [ ] Resolver necessidade de backfills e acompanhar job tardio de gravações.
- [ ] Autorizar expressamente a execução da janela. Este documento não executa nem autoriza implicitamente o deploy.
