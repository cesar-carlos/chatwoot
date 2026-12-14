# Scripts do fork

[Documentação geral](../README.md) · [Preparação local](setup/README.md) · [Operação e recuperação](production/README.md)

## Qual ambiente você usa?

- **Containers do fork** — consulte a [migração para containers](production/README.md#migração-do-fork-para-containers) e o [Compose](../../docker-compose.fork-migration.yaml). Nesse ambiente, Rails e Sidekiq rodam em containers e o Nginx permanece no host. Os scripts nativos de setup, deploy e verificação pressupõem outra instalação.
- **Ubuntu com serviços systemd** — siga o [fluxo de instalação nativa](production/README.md#fluxo-completo-de-instalação). Antes de atualizar, confira o repositório, as alterações locais, o backup e o plano de recuperação.
- **Desenvolvimento** — use o [guia local](setup/README.md) para conferir versões, bancos e processos.

## Ferramentas por finalidade

| Arquivo | Uso e efeitos |
| --- | --- |
| [setup/dev.sh](setup/dev.sh) | Instala dependências do sistema e cria bancos locais com nomes fixos. Consulte as ressalvas do guia local. |
| [setup/production.sh](setup/production.sh) | Configura um servidor nativo, incluindo usuário, firewall, Nginx, serviços e credenciais. |
| [production/deploy.sh](production/deploy.sh) | Por padrão substitui o código local pelo remoto, executa migrações, compila assets, verifica o catálogo de recursos e reinicia Puma e Sidekiq. |
| [production/verify.sh](production/verify.sh) | Verifica a instalação nativa. Recebe o domínio como primeiro argumento. |
| [production/redis_migration_snapshot.py](production/redis_migration_snapshot.py) | Captura o DB 0 após a parada dos processos que gravam no Redis. A restauração usa a porta dedicada da migração. |
| [production/webhook_buffer.py](production/webhook_buffer.py) | Retém webhooks durante a manutenção. A entrega pode se repetir. Proteja o SQLite porque contém credenciais e dados de clientes. |
| [production/test_webhook_buffer.py](production/test_webhook_buffer.py) | Testes do buffer de webhooks. |
| [enable-audio-transcription.rb](enable-audio-transcription.rb) e [smoke_test_audio_transcription.rb](smoke_test_audio_transcription.rb) | [Ativação e teste de transcrição](../feature/audio-transcription/enable-audio-transcriptions.md). Confira a conta e o provedor antes de executar. |

## Referências

- [Recuperação após a migração](production/README.md#recuperação-e-rollback)
- [Diagnóstico da instalação nativa](production/README.md#troubleshooting)
- [Histórico técnico do Nginx](production/docs/README.md)
