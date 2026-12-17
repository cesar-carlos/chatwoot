# Chatwoot Production — Fork e Ubuntu 24.04

Operação do fork em containers e referência dos scripts de instalação nativa.

## Escolha o ambiente

- **Containers** — [topologia e migração](#migração-do-fork-para-containers) e [recuperação](#recuperação-e-rollback). Confira as imagens e os serviços ativos antes de intervir. Os registros datados abaixo descrevem operações passadas.
- **Instalação nativa com systemd** — [instalação inicial](#fluxo-completo-de-instalação), [atualizações](#atualizações) e [diagnóstico](#troubleshooting). Esses procedimentos não se aplicam ao host migrado para containers.

[Catálogo de scripts](../README.md) · [Documentação geral](../../README.md)

## Pré-deploy de 17 dez 2026

**Situação às 11h49 de Cuiabá.** A produção continuava na 4.20.2. A candidata 4.21.0 passou no ensaio isolado. Ainda falta decidir como tratar os webhooks do canal WhatsApp Cloud legado e concluir a preparação da janela autorizada. Este registro complementa as [regras de operação em contêineres](#migração-do-fork-para-containers).

### Imagem e recuperação

| Item | Verificação |
|---|---|
| Produção e retorno | Rails e Sidekiq em `315ceb93ff0d6f03862fee1af83b6d38fd132435`. Imagem de retorno conferida, API com banco e filas saudáveis. |
| Main ensaiada | [`51f47f1189699b608aec18404eb7109a884e5633`](https://github.com/cesar-carlos/chatwoot/commit/51f47f1189699b608aec18404eb7109a884e5633). Build local Linux amd64 com `git archive` e `GIT_SHA`. |
| ID da imagem | `sha256:c8086613676ab450f8792a9f81120997ac5e8e8c6e0b9a4fd321d69ebf04bc82` conferido no computador e no laboratório do VPS. A cópia temporária do VPS foi removida. |
| Pacote local | `chatwoot-fork-51f47f1189699b608aec18404eb7109a884e5633.tar.zst`, 511.568.149 bytes. SHA-256 `40f7436c20d280787f247d36165a6d7f387a7e0ff17bd7903f363437b7fe2455`. |
| Restauração isolada | PostgreSQL restaurado em 145 s e Redis a partir de um snapshot anterior, em rede interna sem worker ou acesso a provedores. As dez migrações levaram 17,3 s. A cópia passou de 271 para 281 registros, sete deles históricos. A produção permaneceu em 271. |
| Integridade | As 15 contagens conferiram, incluindo 1.109.358 mensagens. As comparações de permissões, flags, canais, marca e inscrições coincidiram. Cinco anexos conferiram com o inventário e o checksum do banco. |
| Aplicação | Zeitwerk, API, login, 17 recursos de frontend, smoke PWA em HTTPS interno, permissões, upload, Libvips e FFmpeg passaram. A imagem anterior abriu a cópia migrada e passou nas verificações de API, login e recursos. O ensaio não cobriu efeitos externos nem o retorno após novas escritas. |

### Notificações da instalação

O operador definiu uso exclusivo da **PWA**. Depois do ensaio, foi feito backup criptografado das configurações e os valores de `FIREBASE_PROJECT_ID` e `FIREBASE_CREDENTIALS` foram limpos em transação. As 151 demais configurações foram preservadas, incluindo 15 de PWA, VAPID e marca. **Não restaurar a credencial inválida do backup anterior durante a troca.**

O teste público da 4.20.2 passou. Houve [confirmação em Android](../../feature/pwa/README.md#entrega-observada-em-android) com a PWA aberta, minimizada e fechada. As 25 inscrições Web Push verificadas usam provedores aceitos na 4.21.0. A validação da PWA no iOS e a confirmação em aparelhos após a troca seguem na [matriz manual](../../feature/pwa/implementation-plan.md#homologação-manual-obrigatória).

Ainda há 16 inscrições `fcm` de 13 usuários. Com o relay habilitado, o servidor ainda pode enviar notificações dessas inscrições ao Chatwoot Hub. Um teste nativo retornou `UNREGISTERED` mesmo com HTTP 200 do Hub. O teste nativo e a configuração de uma conta Firebase própria ficam fora dos requisitos da PWA. Para encerrar os envios pelo relay, a recomendação é configurar `ENABLE_PUSH_RELAY_SERVER=false` no ambiente privado de Rails e Sidekiq em alteração autorizada. Manter os campos Firebase vazios e preservar VAPID e as inscrições de navegador. Na data desta verificação, o relay continuava habilitado.

### Pendências para a troca

Na consulta, havia 57 GiB livres, dois jobs agendados e nenhum em execução, na fila ou aguardando nova tentativa. Não havia importação, exportação ou campanha em processamento. Os backups anteriores já estavam defasados em mais de 1.600 mensagens. Repetir as consultas na janela.

1. **Antes da janela**, decidir como tratar o único canal WhatsApp Cloud sem segredo do aplicativo. Configurar e validar a assinatura ou registrar explicitamente a manutenção da exceção legada apenas nas duas variantes desse canal. A lista privada conferiu com 33 rotas Evolution Go, duas Wavoip e duas Cloud. Os seis testes simulados do buffer passaram. Revalidar a lista e ensaiar retenção e reentrega sem tráfego de clientes.
2. **Preparar a imagem.** Reconfirmar o SHA publicado, conferir o espaço, transferir o pacote, verificar o SHA-256 antes da carga e o ID no VPS. Preservar a imagem anterior. Se o SHA escolhido mudar, reconciliar a versão com a imagem e repetir as verificações pertinentes.
3. **Na janela autorizada**, conferir filas, agenda, campanhas e importações. Ativar retenção e manutenção, impedir novas escritas e aguardar os jobs ativos. Finalizar e verificar backups consistentes do PostgreSQL, Redis e configuração atual, mais o delta de anexos e as exclusões desde a base. Validar a recuperação conjunta. A amostra de anexos e os snapshots do ensaio não cobrem o ponto de corte.
4. **Durante a troca**, conferir as versões de migração por identificador e aplicar somente as pendentes. Usar a mesma imagem em Rails e Sidekiq. Conferir serviços, uploads, permissões e [smoke no domínio](../../feature/pwa/implementation-plan.md#smoke-público). Reentregar os webhooks com deduplicação e acompanhar os pendentes. Antes de qualquer retorno após novas escritas, reconciliar dados e efeitos externos.

## Atualização de relatórios de atendimento — 1/dez/2026

A atualização autorizada foi ativada no host `hostinger_prod` a partir do commit
`1405ebbe07f0a3aa7a6476432d243f543d71a7b6`, integrado à `main` do fork.
Rails e Sidekiq usam a imagem `chatwoot-fork:1405ebbe07f0a3aa7a6476432d243f543d71a7b6`.
A imagem anterior `chatwoot-fork:88664616c2d6940dbd62713d30559c128efbf915` foi
preservada para rollback, junto com `chatwoot-fork:af8b40cb4`.
O repositório em `/root/chatwoot` recebeu `git pull --ff-only origin main`.

- A única branch remota pendente em `origin/main` era
  `codex/service-session-min-three`; o fast-forward publicou o commit acima.
- Contrato ativo: atendimento realizado com **3** mensagens públicas do agente
  (texto, áudio ou eco de celular/WhatsApp). Mensagens do cliente não entram.
- Sem migração de banco. PostgreSQL, Redis, Nginx, Evolution Go e o bind mount
  de anexos não foram substituídos.
- A imagem foi construída no host a partir de `git archive`, com builder legado
  (`DOCKER_BUILDKIT=0`; o componente buildx não está instalado).
- Após a troca: API 4.20.2 com banco e filas `ok`, Rails `healthy`, Sidekiq no ar.
  Backup privado dos `.env` em `/root/chatwoot-backups/pre-update-20261201`.

Rollback da aplicação: restaurar `compose.env.before-deploy` desse diretório em
`/root/chatwoot-containers/.env` e executar nesse diretório
`docker compose up -d --no-deps --force-recreate rails sidekiq`.
Não executar rollback de banco nem `docker compose down -v`.

## Atualização integrada da main — 30/nov/2026

A atualização autorizada foi ativada no host `hostinger_prod` a partir do commit
`88664616c2d6940dbd62713d30559c128efbf915`, integrado à `main` do fork.
Rails e Sidekiq usam a imagem `chatwoot-fork:88664616c2d6940dbd62713d30559c128efbf915`;
a imagem anterior `chatwoot-fork:af8b40cb4` foi preservada para rollback.
O repositório em `/root/chatwoot` recebeu `git pull --ff-only origin main`.

- Foram integradas as branches de relatórios qualificados, automação interativa,
  revisão de recebimento Evolution Go, Wavoip, conexão pessoal ChatGPT, rules e
  operação em containers. Conflitos antigos de testes/documentação Evolution Go
  preservaram os contratos já corrigidos na main. O relatório de sessões
  integrado nessa atualização qualificava atendimento realizado com **5**
  mensagens públicas humanas. O contrato de 1/dez/2026 (mínimo 3) foi ativado
  depois; ver a seção correspondente.
- Validação local: suíte Ruby principal com 828 exemplos aprovados, suíte
  complementar com 66 exemplos aprovados (há sobreposição), 434 testes frontend,
  seis testes dos utilitários operacionais, lint direcionado, build de assets,
  `git diff --check` e inventário com 771 marcadores FORK.
- A imagem foi construída de um `git archive`, sem arquivos privados do host.
  O dump foi restaurado em PostgreSQL temporário numa rede Docker interna.
  As duas migrações ChatGPT, ausência de migrações pendentes, `zeitwerk:check`
  e saúde da API passaram nessa imagem. As contagens de conversas e mensagens
  permaneceram iguais após a migração isolada.
- Em produção, foram aplicadas somente as duas migrações aditivas ChatGPT.
  Jobs ativos foram aguardados antes da recriação de Rails/Sidekiq. PostgreSQL,
  Redis, Nginx, Evolution Go e o bind mount de anexos não foram substituídos.
  Houve uma breve indisponibilidade durante a inicialização do Rails.
- Após a troca: API com banco/filas em `ok`, login HTTP 200, cinco assets HTTP 200
  e nenhum restart dos containers da aplicação na janela de verificação.
  Não foram disparados testes manuais de mensagens ou chamadas para clientes.
- `CHATGPT_WEB_ENABLED`, `CHATGPT_WEB_APPROVED` e
  `CHATGPT_WEB_BACKGROUND_APPROVED` permanecem `false`.
  A habilitação externa da OpenAI continua pendente.

### Backup e recuperação desta atualização

Os arquivos privados permanecem somente no VPS, em
`/root/chatwoot-backups/pre-update-20261130`. O conjunto validado contém
`database.dump.enc`, `config-corrected.tar.gz.enc`, `redis.rdb.enc`,
`SHA256SUMS` e o dump imediatamente anterior ao deploy
`database-before-deploy.dump.enc`, com `final-database.sha256`.
A chave protegida existente continua em
`/root/chatwoot-container-migration/backups/backup.key`.
`config.tar.gz.enc` é um arquivamento interrompido, fora do manifesto validado;
não usá-lo para recuperação. Ele foi mantido após bloqueio da revisão automática
à sua exclusão. Os anexos ativos foram preservados no bind mount; este conjunto
não contém uma nova cópia completa dos anexos.

Para um rollback autorizado da aplicação, restaurar os arquivos privados
`compose.env.before-deploy` e `app.env.before-deploy` desse diretório nos
respectivos `.env` e `app.env` de `/root/chatwoot-containers`, e executar
nesse diretório `docker compose up -d --no-deps --force-recreate rails sidekiq`.
Verificar imagem, API, painel e workers. As tabelas aditivas podem permanecer:
não executar rollback destrutivo de banco nem restaurar dump sobre atendimentos
novos. Não remover a imagem anterior nem os backups durante os testes.

### Histórico de erros de FCM

Para o estado atual da instalação, consulte [Notificações da instalação](#notificações-da-instalação).

Os metadados das filas apontaram falhas de notificações push/FCM
(`MultiJson::ParseError` e `Notification::FcmService::TokenUnavailable`).
As mesmas classes já existiam no histórico anterior ao deploy; o código FCM e
push não mudou entre as imagens daquele deploy. Preserve a privacidade dos logs e omita payloads, destinatários e credenciais.

## Migração do fork para containers

O host `hostinger_prod` foi migrado em 29/nov/2026 (America/Cuiaba) de releases
em `/root/chatwoot/.codex/releases`, RVM e PM2 para
[`docker-compose.fork-migration.yaml`](../../../docker-compose.fork-migration.yaml).
Os scripts nativos abaixo presumem outra topologia e não devem ser executados
diretamente nesse host.

- Construir a imagem do fork a partir de um `git archive` do SHA revisado,
  nunca a partir do diretório de produção com `.env`, storage e backups.
  O Dockerfile aceita `--build-arg GIT_SHA=<sha>` e respeita o lockfile pnpm.
- Fazer a [conferência da versão da PWA](../../feature/pwa/implementation-plan.md#conferência-da-versão)
  no commit aprovado, no ensaio, na troca e em caso de rollback. Registrar
  as versões do Chatwoot e da PWA junto com o SHA completo e o ID da imagem.
- Fixar `CHATWOOT_IMAGE`, `CHATWOOT_POSTGRES_IMAGE` e `CHATWOOT_REDIS_IMAGE`
  no `.env` operacional privado. Fixar imagens de dados por digest.
- O Compose exige suporte a `env_file.format: raw`. Os valores de `app.env`
  e `postgres.env` são literais, sem aspas de shell, e os arquivos têm modo
  0600. Não converter segredos contendo espaços, `$` ou `#` por interpolação.
- PostgreSQL e Redis dedicados publicam somente em 127.0.0.1:55432 e :56379.
  Rails e Sidekiq usam a rede do host para preservar URLs existentes de
  providers em localhost; Rails escuta apenas em 127.0.0.1:3000. Nginx fica
  no host. Não iniciar Rails enquanto o processo PM2 ocupar a mesma porta.
- Anexos permanecem no bind mount `/root/chatwoot/storage`. O banco e as
  filas são restaurados em diretórios exclusivos do novo stack. Não reutilizar
  PGDATA de outro servidor, nem executar `down -v` ou `docker system prune`.
- Ensaiar o restore e as migrações numa rede Docker `--internal`, sem worker
  ou acesso aos providers reais. A imagem fornece Ruby 3.4.13; comandos
  `bundle exec` dentro dela não dependem de rbenv/RVM do host.
- A troca requer manutenção, término dos jobs ativos, backup consistente e
  retenção de webhooks. [`webhook_buffer.py`](webhook_buffer.py) escuta apenas
  em loopback e confirma os POSTs dos providers atendidos somente após commit
  SQLite durável. Tokens, headers e payloads ficam em arquivo privado; nunca
  registrar paths com tokens. APIs comuns recebem 503 durante a janela.
  O modo `serve` exige `--allowlist` com rotas e autenticação extraídas dos
  canais ativos. Rejeita instâncias desconhecidas e tokens/assinaturas inválidos;
  o modo Cloud legado sem app secret só pode ser preservado explicitamente.
- Reentrega é **pelo menos uma vez**: em falha entre o aceite do Chatwoot e o
  registro local da entrega, o evento pode repetir. A autenticação e deduplicação
  continuam no Chatwoot. Replays com resposta não-2xx ficam pendentes e interrompem
  o lote; não apagar eventos para forçar conclusão.
- [`redis_migration_snapshot.py`](redis_migration_snapshot.py) captura somente
  DB 0 no Redis nativo, após parar os writers. Restaura apenas em localhost:56379,
  preservando payloads binários e o vencimento absoluto dos TTLs. **A restauração
  esvazia DB 0 desse destino**: conferir o container e a porta antes de executá-la.
  Não modificar DB 1 do Redis nativo, usado por outra aplicação.
- Preservar release, runtime e bancos nativos para rollback. Depois de novas
  escritas/envios, não reativar a instalação antiga sem reconciliar dados e
  efeitos externos. Limpar apenas artefatos inventariados após validar o novo
  backup; manter o conjunto de recuperação desta migração.

Os scripts operacionais não fazem deploy automático. Testes do buffer:
`python3 -B doc/scripts/production/test_webhook_buffer.py`.

### Imagem e ensaio de 29/nov/2026

- Base do fork: `origin/main` em `cc67d6c8cf4b0aa8d9162570c4a78b306f01fa4d`,
  Chatwoot **4.20.2**. A imagem acrescenta as correções de preparação para
  containers da branch `codex/production-containers` até `af8b40cb4`:
  isolamento do contexto, revisão do build de assets e dependência FFmpeg.
- Imagem local: `chatwoot-fork:af8b40cb4`, ID
  `sha256:d9ae95283994d7500ca4123821f55a47970d3e5258f9bbb392347233be26fde8`.
  O arquivo `/app/.git_sha` registra o commit completo. A imagem não contém
  `.env` nem o diretório `local` do host.
- O restore de ensaio preservou o locale `C.UTF-8` da origem e aplicou as
  **23 migrações** pendentes. As contagens das 12 tabelas verificadas, incluindo
  998.445 mensagens, e os fingerprints de providers, Wavoip, branding e flags
  de contas permaneceram iguais, descontando a nova flag upstream `data_import`.
- `zeitwerk:check`, carregamento das classes Evolution Go, conversão de áudio
  sintético, API de saúde, login e 17 assets de frontend/branding passaram.
  O ensaio usou uma rede Docker interna, sem worker ou acesso aos providers.
- A regressão do initializer STUN tem cinco exemplos RSpec aprovados e lint
  aprovado. O buffer de webhooks tem seis testes simulados aprovados.
- A regra de relatórios com cinco interações está em
  `codex/service-session-qualification`; ela não fazia parte dessa base da
  `main` e não deve ser apresentada como incluída nesta imagem. Depois disso,
  a regra de 5 foi integrada à `main` em 30/nov/2026; o contrato ainda não
  publicado (mínimo 3 mensagens do agente) está em
  `codex/service-session-min-three`.

Os arquivos privados da operação ficam em `/root/chatwoot-container-migration`,
e o Compose de execução em `/root/chatwoot-containers/compose.yaml`. O backup
inicial de anexos, criptografado, fica no computador administrativo em
`D:\Developer\Node\chatwoot\local\production-backups\2026-11-29-containers`.
O arquivo `storage-base.tar.gz.enc` foi lido integralmente e contém 168.611
arquivos, com 39.140.264.432 bytes de anexos. **Por decisão do administrador,
o pacote final `final-recovery.tar.gz.enc` fica somente no VPS**, em
`/root/chatwoot-container-migration/backups`. Ele tem 411.251.232 bytes e foi
descriptografado e validado no próprio servidor. A cópia local de anexos não
é um backup completo do estado final: a recuperação também precisa do pacote
final, dos registros de validação e da chave privada `backup.key`.

Os arquivos `.enc` usam OpenSSL AES-256-CBC com PBKDF2 e 200.000 iterações.
Conservar os checksums SHA-256 e os registros de validação junto aos arquivos.
Nunca publicar a chave, os dumps, as configurações ou o buffer no Git.

### Estado após o corte

- Rails e Sidekiq executam a imagem acima. PostgreSQL e Redis têm volumes
  dedicados e acesso publicado somente em loopback. Os quatro serviços usam
  `restart: unless-stopped`; Nginx permanece no host.
- O snapshot final registrou 13 contas, 74 usuários, 22.375 contatos,
  13.583 conversas, 998.445 mensagens e 38 caixas de entrada. O restore e as
  migrações preservaram as contagens e os fingerprints conferidos.
- A árvore final de anexos tem 166.996 arquivos e 38.543.298.778 bytes.
  A comparação com a cópia inicial registrou zero arquivos novos/alterados
  e 1.615 caminhos já ausentes na origem, registrados em `storage-deleted.json`.
  A sincronização alterou apenas a cópia de backup; não removeu anexos da origem.
- O estado final foi capturado com os writers nativos parados. O marcador
  dessa parada é `2026-11-30T01:24:00Z`; o tráfego foi restabelecido em
  `2026-11-30T01:35:31Z`. O Nginx entrou em manutenção pouco antes da parada.
- Dois webhooks recebidos durante a manutenção foram reentregues com sucesso,
  sem pendências. O serviço `chatwoot-migration-buffer` está desabilitado;
  `webhook-buffer-final.sqlite3` conserva o registro privado das entregas.
- `chatwoot-web` e `chatwoot-worker` foram retirados do PM2, e seu estado foi
  salvo. As outras duas aplicações geridas pelo PM2 permaneceram inalteradas.
  O container Evolution Go não foi atualizado nem reiniciado pela migração.
- A API pública responde 4.20.2, com banco e filas saudáveis. Na verificação
  pós-corte, Rails e Sidekiq não tinham reinícios ou logs ERROR/FATAL. A fila
  de falhas históricas continuou com 7.727 registros, já existentes na origem;
  não houve reenvio em massa desses jobs.
- Foram removidos o banco `chatwoot_rehearsal`, sua rede temporária, seus
  dumps/snapshots descartáveis, o contexto de build, dois containers de build
  falhos, quatro imagens intermediárias identificadas e o backup antigo
  `deploy-b213933677`. Não houve limpeza global de imagens ou volumes Docker.
  Os backups atuais, o release nativo e os bancos nativos foram preservados.

Após essa validação, o administrador autorizou uma segunda limpeza: remoção
da cópia extra `/root/chatwoot-container-migration/backups/storage`, das imagens
Docker sem uso e dos quatro volumes sem vínculo com qualquer container.
Foram consideradas também referências de containers parados e dependências
de imagens; não foi usado `--force`. Os 20 containers mantiveram seus IDs,
imagens, estados e horários de início, sem reinicialização.

O pacote final de 411.251.232 bytes, a chave, os manifests, os dumps e os anexos
ativos em `/root/chatwoot/storage` foram preservados. **A cópia completa de
anexos do ponto de corte agora depende do arquivo externo
`storage-base.tar.gz.enc`**, combinado com o pacote final mantido no VPS.
Antes da exclusão, foram conferidos o checksum e a leitura do pacote final,
a presença da cópia externa verificada e a consistência entre o inventário
base, as 1.615 exclusões e o inventário final. A auditoria dessa limpeza fica
em `/root/chatwoot-container-migration/authorized-cleanup-results.json`.

Verificação operacional (sem exibir arquivos de ambiente):

```bash
cd /root/chatwoot-containers
docker compose ps
curl --fail --silent --show-error https://chat.se7esistemassinop.com.br/api
```

### Recuperação e rollback

Parte do conjunto de recuperação fica em `/root/chatwoot-container-migration/backups`:
dump PostgreSQL final, snapshot Redis DB 0, configuração privada anterior,
inventários antes/depois, pacote criptografado e registros dos webhooks.
A cópia base dos anexos e a chave também estão no computador administrativo,
no diretório informado acima. Para reconstruir os anexos do ponto de corte,
descriptografar essa base em um diretório isolado, aplicar o delta e as exclusões
de `storage-deleted.json` somente nessa árvore restaurada e conferir
`storage-final-inventory.json`. O pacote final do VPS sozinho não contém todos
os anexos. O código exato da imagem também foi arquivado no computador
administrativo como `source-af8b40cb4.tar.gz`.

Para inspecionar o pacote, extrair em um diretório novo e privado; não extrair
sobre a aplicação em execução:

```bash
set -o pipefail
mkdir -m 700 /root/chatwoot-restore-review
cd /root/chatwoot-container-migration/backups
sha256sum -c final-recovery.sha256
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
  -pass file:backup.key -in final-recovery.tar.gz.enc \
  | tar -xz -C /root/chatwoot-restore-review
```

O rollback exige nova manutenção e parada de Rails/Sidekiq nos containers
antes de qualquer troca de banco ou inicialização do release nativo. Não usar
`db:rollback` como estratégia: há migrações de dados sem reversão completa.
Preservar primeiro um novo snapshot da instalação em containers.

O release anterior é `/root/chatwoot/.codex/releases/b213933677`; as definições
para recriar somente seus dois processos estão em
`backups/config-before/pm2-restore.json`. A instalação anterior usa PostgreSQL
5432 e Redis 6379 DB 0; o Redis nativo também atende outra aplicação no DB 1.
Nunca restaurar ou esvaziar o Redis nativo inteiro, nem executar `down -v`.

**Após a liberação do tráfego, o banco nativo ficou desatualizado.** Reativá-lo
diretamente perderia novas escritas e poderia repetir envios. Antes de voltar
ao release anterior, reconciliar dados, filas e efeitos externos ocorridos
após o corte e validar o restore isoladamente. O histórico do buffer auxilia
essa análise, mas não substitui o backup das novas escritas da aplicação.

## Arquitetura

**Daqui em diante, as instruções tratam da instalação nativa em Ubuntu com systemd.** Para o host migrado, volte à [seção de containers](#migração-do-fork-para-containers).

```
Internet → Nginx (reverse proxy, SSL) → Puma (app server) → Rails App
                                     ↓
                                  Sidekiq (background jobs)
                                     ↓
                            PostgreSQL + Redis
```

## Scripts Disponíveis

### 1. `setup/production.sh`

**Propósito**: Configuração inicial completa do servidor

**Execução**: Uma única vez, como root

```bash
sudo bash doc/scripts/setup/production.sh
```

**O que faz**:
- Instala PostgreSQL 16, Redis, Nginx
- Instala Ruby 3.4.4 (via rbenv) e Node 24
- Cria usuário dedicado `chatwoot`
- Configura Nginx como reverse proxy
- Cria serviços systemd (puma, sidekiq)
- Configura firewall (UFW)
- Gera credenciais seguras

**Após execução**, siga o [passo 2](#passo-2-deploy-da-aplicação) para preservar o modelo de configuração e instalar a versão de Ruby do projeto.

### 2. `production/deploy.sh`

**Propósito**: Deploy e atualizações da aplicação

**Antes de executar**, confira o [procedimento de atualização](#atualizações). O script substitui alterações locais, migra o banco e reinicia serviços.

```bash
sudo -u chatwoot REPO_URL=https://github.com/cesar-carlos/chatwoot.git DEPLOY_BRANCH=main bash doc/scripts/production/deploy.sh
```

**O que faz**:
- Em um checkout com diretório `.git`, redefine a URL de `origin`, busca o remoto, seleciona a branch e executa `git reset --hard` contra a referência remota. Alterações locais rastreadas são descartadas. O padrão é `cesar-carlos/chatwoot`, branch `main`.
- `DEPLOY_SKIP_GIT_PULL=true` pula somente a sincronização do Git. As etapas seguintes continuam ativas.
- Atualiza dependências (bundle, pnpm)
- Executa migrations do banco
- Recompila assets
- Limpa temporários, prepara diretórios, verifica o catálogo de recursos e reinicia Puma e Sidekiq via sudo.

### 3. `production/verify.sh`

**Propósito**: Verificação automatizada pós-instalação

**Execução**: Após setup ou quando houver problemas

```bash
sudo bash doc/scripts/production/verify.sh chat.seudominio.com
```

**O que verifica**:
- Status de todos os serviços
- Configuração crítica do Nginx (incluindo `underscores_in_headers`)
- Certificados SSL e validade
- Portas e firewall
- Conectividade HTTP/HTTPS/Backend
- Banco de dados e conexões
- Redis
- Variáveis de ambiente (.env)
- Enterprise (`INSTALLATION_PRICING_PLAN` e `chatwoot:self_hosted_enterprise:verify`)
- Logs de erro

**Resultado**: Retorna 0 (OK), ou lista erros/avisos que precisam correção

**Inclui verificação Enterprise**: O script também verifica `INSTALLATION_PRICING_PLAN` e executa `chatwoot:self_hosted_enterprise:verify`.

### 4. Enterprise (produção)

**Verificar status Enterprise**:
```bash
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && export PATH="$HOME/.rbenv/bin:$PATH" && eval "$(rbenv init -)" && RAILS_ENV=production bundle exec rails chatwoot:self_hosted_enterprise:verify'
```

**Habilitar features Enterprise em todas as contas** (após configurar `INSTALLATION_PRICING_PLAN=enterprise` no `.env`):
```bash
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && export PATH="$HOME/.rbenv/bin:$PATH" && eval "$(rbenv init -)" && RAILS_ENV=production bundle exec rails chatwoot:self_hosted_enterprise:enable'
```

**Pré-requisito**: Adicione `INSTALLATION_PRICING_PLAN=enterprise` no `.env` e reinicie os serviços (`sudo systemctl restart chatwoot-puma chatwoot-sidekiq`).

## Diferenças: Desenvolvimento vs Produção

| Aspecto | Desenvolvimento | Produção |
|---------|----------------|----------|
| **Servidor web** | Puma standalone (dev mode) | Nginx + Puma (localhost:3000) |
| **Process manager** | Overmind/Foreman | systemd |
| **Banco de dados** | PostgreSQL (peer auth) | PostgreSQL (password) |
| **SSL/TLS** | Não | Let's Encrypt |
| **Assets** | Live compilation | Precompilados |
| **Logs** | Console/arquivo | systemd journal + Nginx logs dedicados |
| **Usuário** | Seu usuário | Usuário dedicado `chatwoot` |
| **Firewall** | Não configurado | UFW habilitado |
| **Cache** | Desenvolvimento | Production |
| **Email** | Letter opener / console | SMTP real |
| **Nginx keepalive** | N/A | 32 conexões persistentes |
| **Timeouts** | Curtos | Estendidos (uploads: 1h, WS: 10h) |
| **Headers críticos** | Automático | `underscores_in_headers on` |
| **WebSocket (/cable)** | Genérico | Rota dedicada otimizada |

## ⚙️ Configurações Nginx Otimizadas

O script de produção inclui configurações otimizadas baseadas em melhores práticas:

### Características Críticas

- ✅ **`underscores_in_headers on`** - OBRIGATÓRIO para autenticação Chatwoot
- ✅ **Upstream com keepalive** - 32 conexões persistentes (↑30% performance)
- ✅ **SSL robusto** - TLS 1.2/1.3, ciphers modernos, session cache
- ✅ **Timeouts estendidos** - 1h para uploads, 10h para WebSocket
- ✅ **Rotas otimizadas** - `/cable` (WebSocket), `/rails/active_storage/` (uploads)
- ✅ **Buffering inteligente** - Desabilitado para uploads e WebSocket
- ✅ **Headers de segurança** - HSTS, X-Frame-Options, Referrer-Policy
- ✅ **HTTP/2 reuseport** - Melhor performance multi-core

📖 **Documentação completa:** Veja `docs/improvements.md` para detalhes técnicos.

## Fluxo Completo de Instalação

### Passo 1: Configuração inicial do servidor

```bash
# 1. Em um servidor Ubuntu 24.04 limpo
sudo apt update && sudo apt upgrade -y

# 2. Configure DNS (A record apontando para o servidor)
# Exemplo: chat.seudominio.com → IP_DO_SERVIDOR

# 3. Execute o script de setup
sudo bash doc/scripts/setup/production.sh
# Informe o domínio quando solicitado
```

### Passo 2: Deploy da aplicação

O setup grava `.env.template` com credenciais em `/home/chatwoot/chatwoot`. O Git exige um destino vazio para o clone. Em um servidor novo, confirme que a pasta contém **somente** esse modelo. Se houver uma instalação, preserve os dados e consulte [Atualizações](#atualizações).

Execute como usuário `chatwoot` em uma sessão Bash (`sudo -iu chatwoot`). O bloco interrompe a preparação se encontrar outros arquivos e guarda o modelo em uma pasta privada fora do repositório.

```bash
(
  set -eu
  cd /home/chatwoot
  test -f chatwoot/.env.template
  test "$(ls -A chatwoot)" = ".env.template"
  umask 077
  backup=$(mktemp -d "$HOME/config-inicial.XXXXXXXX")
  echo "Modelo salvo em $backup"
  chmod 600 chatwoot/.env.template
  mv chatwoot/.env.template "$backup/"
  git clone --branch main https://github.com/cesar-carlos/chatwoot.git chatwoot
  install -m 600 "$backup/.env.template" chatwoot/.env
)
```

Prossiga somente após sucesso. Revise `/home/chatwoot/chatwoot/.env` no editor e confirme domínio, banco, Redis, armazenamento e segredos. Confira a revisão do código e as versões de Node e pnpm no [guia de preparação](../setup/README.md). O setup instala Ruby 3.4.4, mas o fork seleciona a versão em [`.ruby-version`](../../../.ruby-version).

Ainda como `chatwoot`, prepare a instalação inicial com o banco novo já configurado. `db:prepare` carrega os dados iniciais ao criar a estrutura de um banco vazio.

```bash
(
  set -e
  cd /home/chatwoot/chatwoot
  export PATH="$HOME/.rbenv/bin:$PATH"
  eval "$(rbenv init -)"
  rbenv install -s "$(cat .ruby-version)"
  bundle config set --local without "development test"
  bundle install
  pnpm install --ignore-scripts
  export RAILS_ENV=production
  bundle exec rails db:prepare
  NODE_OPTIONS="--max-old-space-size=4096" bundle exec rails assets:precompile
  mkdir -p storage tmp/sockets
  bundle exec rails chatwoot:features:verify_catalog
)
```

Após concluir, use `exit` para voltar ao usuário administrativo. Em caso de erro, diagnostique a etapa antes de iniciar os serviços.

### Passo 3: Configure SSL

```bash
# Let's Encrypt (gratuito)
sudo certbot --nginx -d chat.seudominio.com

# Renovação automática já está configurada via systemd timer
```

### Passo 4: Inicie os serviços

```bash
sudo systemctl start chatwoot-puma
sudo systemctl start chatwoot-sidekiq
sudo systemctl enable chatwoot-puma
sudo systemctl enable chatwoot-sidekiq
```

### Passo 5: Verifique

```bash
# Script de verificação automatizada (RECOMENDADO)
sudo bash doc/scripts/production/verify.sh chat.seudominio.com

# Ou manualmente:
# Status dos serviços
sudo systemctl status chatwoot-puma
sudo systemctl status chatwoot-sidekiq

# Logs em tempo real
sudo journalctl -u chatwoot-puma -f
sudo journalctl -u chatwoot-sidekiq -f

# Acesse https://chat.seudominio.com
```

**O script de verificação checa:**
- ✓ Serviços (nginx, postgresql, redis, puma, sidekiq)
- ✓ Configuração Nginx (incluindo `underscores_in_headers`)
- ✓ SSL e certificados
- ✓ Portas e firewall
- ✓ Conectividade HTTP/HTTPS
- ✓ Banco de dados
- ✓ Variáveis de ambiente
- ✓ Logs

## Comandos Úteis

### Gerenciamento de Serviços

```bash
# Reiniciar serviços
sudo systemctl restart chatwoot-puma
sudo systemctl restart chatwoot-sidekiq

# Parar serviços
sudo systemctl stop chatwoot-puma
sudo systemctl stop chatwoot-sidekiq

# Ver logs
sudo journalctl -u chatwoot-puma -f        # tempo real
sudo journalctl -u chatwoot-puma -n 100    # últimas 100 linhas
sudo journalctl -u chatwoot-sidekiq --since "1 hour ago"
```

### Rails Console

```bash
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && RAILS_ENV=production bundle exec rails console'
```

### Migrações

```bash
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && RAILS_ENV=production bundle exec rails db:migrate'
```

### Backup do Banco

```bash
# Backup
sudo -u postgres pg_dump chatwoot_production > backup_$(date +%Y%m%d).sql

# Restaurar
sudo -u postgres psql chatwoot_production < backup_20260225.sql
```

## Troubleshooting

### Serviço não inicia

```bash
# Verifique logs detalhados
sudo journalctl -u chatwoot-puma -n 200
sudo systemctl status chatwoot-puma

# Teste manual
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && RAILS_ENV=production bundle exec puma -C config/puma.rb'
```

### Erro de permissão

```bash
# Corrija ownership
sudo chown -R chatwoot:chatwoot /home/chatwoot/chatwoot

# Permissões de socket e storage (Active Storage)
sudo mkdir -p /home/chatwoot/chatwoot/tmp/sockets /home/chatwoot/chatwoot/storage
sudo chown -R chatwoot:chatwoot /home/chatwoot/chatwoot/tmp/sockets /home/chatwoot/chatwoot/storage
```

### Erro ao enviar anexos/arquivos (storage)

Quando `ACTIVE_STORAGE_SERVICE=local`, os uploads vão para `storage/`. Se a pasta não existir ou tiver permissões incorretas, o envio de arquivos falha.

```bash
# Crie a pasta e corrija permissões
sudo mkdir -p /home/chatwoot/chatwoot/storage
sudo chown chatwoot:chatwoot /home/chatwoot/chatwoot/storage
sudo systemctl restart chatwoot-puma chatwoot-sidekiq
```

O script de deploy (`deploy.sh`) já cria `storage/` automaticamente em cada atualização.

### Erro 502 Bad Gateway

```bash
# Verifique se Puma está rodando
sudo systemctl status chatwoot-puma

# Verifique socket do Puma
ls -la /home/chatwoot/chatwoot/tmp/sockets/puma.sock

# Verifique logs do Nginx
sudo tail -f /var/log/nginx/error.log
```

### Erro 403 no Nginx após deploy

```bash
# Garanta que o Nginx consiga atravessar o home e ler arquivos públicos
sudo chmod o+x /home/chatwoot
sudo chmod -R o+rX /home/chatwoot/chatwoot/public
sudo systemctl restart nginx
```

### Assets não carregam

```bash
# Recompile assets
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && RAILS_ENV=production bundle exec rails assets:clobber'
sudo -u chatwoot bash -c 'cd /home/chatwoot/chatwoot && RAILS_ENV=production bundle exec rails assets:precompile'
```

## Monitoramento

### Recursos do Sistema

```bash
# CPU e memória
htop

# Espaço em disco
df -h

# Processos Chatwoot
ps aux | grep -E 'puma|sidekiq'
```

### Performance do Banco

```bash
# Conexões ativas
sudo -u postgres psql -c "SELECT count(*) FROM pg_stat_activity WHERE datname='chatwoot_production';"

# Queries lentas (configure log_min_duration_statement no postgresql.conf)
sudo tail -f /var/log/postgresql/postgresql-16-main.log
```

## Atualizações

### Atualizar aplicação

Confirme a autorização para migrações e reinícios, o backup recuperável do banco, anexos e configuração e a revisão de destino. Confira `git status --short`, `git remote -v` e `git branch --show-current` como usuário da aplicação. Se houver trabalho local ou outro remoto, interrompa a atualização e reconcilie as diferenças antes do deploy. O script usa `reset --hard` e requer permissão para reiniciar as duas unidades via sudo.

```bash
# Na raiz do checkout nativo, após as verificações acima
sudo -u chatwoot REPO_URL=https://github.com/cesar-carlos/chatwoot.git DEPLOY_BRANCH=main bash doc/scripts/production/deploy.sh
```

Após a execução, confirme o SHA com `git rev-parse HEAD`, verifique as unidades e execute a [verificação pós-instalação](#passo-5-verifique).

### Atualizar sistema operacional

```bash
sudo apt update
sudo apt upgrade -y
sudo reboot  # se necessário
```

### Atualizar Ruby

Use a versão declarada no código que será implantado. Como usuário `chatwoot`, na raiz da aplicação, execute antes da instalação das dependências:

```bash
export PATH="$HOME/.rbenv/bin:$PATH"
eval "$(rbenv init -)"
rbenv install -s "$(cat .ruby-version)"
ruby -v
```

## Segurança

### Checklist

- ✅ Firewall (UFW) habilitado
- ✅ SSL/TLS configurado (Let's Encrypt)
- ✅ Usuário dedicado (não root)
- ✅ Senha forte no banco de dados
- ✅ Secret key aleatória
- ✅ HTTPS forçado
- ⚠️ Configure backups regulares
- ⚠️ Configure monitoramento (Datadog, New Relic, etc)
- ⚠️ Configure fail2ban para proteção contra brute force

### Hardening adicional

```bash
# Desabilitar login root via SSH
sudo nano /etc/ssh/sshd_config
# Adicione: PermitRootLogin no
sudo systemctl restart ssh

# Configure fail2ban
sudo apt install fail2ban
sudo systemctl enable fail2ban
```

## Variáveis de Ambiente Importantes

```bash
# Mínimo necessário em .env
POSTGRES_HOST=localhost
POSTGRES_USERNAME=chatwoot
POSTGRES_PASSWORD=<senha-gerada>
POSTGRES_DATABASE=chatwoot_production
REDIS_URL=redis://localhost:6379
RAILS_ENV=production
SECRET_KEY_BASE=<chave-gerada>
FRONTEND_URL=https://chat.seudominio.com
FORCE_SSL=true

# Opcional mas recomendado
ACTIVE_STORAGE_SERVICE=amazon  # ou local
MAILER_SENDER_EMAIL=notifications@seudominio.com
SMTP_ADDRESS=smtp.gmail.com
SMTP_PORT=587
```

## Performance

### Tuning do Puma

Edite `config/puma.rb`:

```ruby
# Ajuste baseado na CPU
workers ENV.fetch("WEB_CONCURRENCY") { 2 }
threads_count = ENV.fetch("RAILS_MAX_THREADS") { 5 }
threads threads_count, threads_count
```

Configure no `.env`:
```bash
WEB_CONCURRENCY=2  # número de workers (CPUs)
RAILS_MAX_THREADS=5
RAILS_MIN_THREADS=5
```

### Tuning do PostgreSQL

```bash
sudo nano /etc/postgresql/16/main/postgresql.conf
```

Para servidor com 4GB RAM:
```
shared_buffers = 1GB
effective_cache_size = 3GB
work_mem = 16MB
maintenance_work_mem = 256MB
```

```bash
sudo systemctl restart postgresql
```

## Custos Estimados

| Serviço | Especificação | Custo/mês (USD) |
|---------|--------------|-----------------|
| VPS | 2 CPU, 4GB RAM, 80GB SSD | $12-24 |
| Domínio | .com | $10-15 |
| SSL | Let's Encrypt | Gratuito |
| **Total** | | **$22-39/mês** |

Provedores recomendados: DigitalOcean, Hetzner, Linode, Vultr

## Suporte

- Documentação oficial: https://www.chatwoot.com/docs/
- GitHub: https://github.com/chatwoot/chatwoot
- Comunidade: https://discord.gg/cJXdrwS
