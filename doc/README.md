# Documentação do fork Chatwoot

| Quero… | Por onde começar |
| --- | --- |
| Preparar o ambiente local | [Desenvolvimento em Linux ou WSL 2](scripts/setup/README.md) |
| Alterar o código | [Regras do projeto](../AGENTS.md) e [arquitetura](../.cursor/rules/architecture.mdc) |
| Revisar mudanças do projeto original | [Fluxo de sincronização](../.cursor/rules/fork-workflow.mdc) e [registro de novembro de 2026](maintenance/upstream-sync-2026-11.md) |
| Consultar a operação em containers | [Guia de produção](scripts/production/README.md) e [Compose do fork](../docker-compose.fork-migration.yaml) |
| Identificar um script e seus efeitos | [Catálogo de scripts](scripts/README.md) |

## Funcionalidades

Os links marcados como **plano** descrevem decisões e etapas de trabalho. Para confirmar o que está disponível em uma instalação, confira a revisão implantada, as permissões e as configurações da conta.

### Contatos, campanhas e automações

- [Importação de dados](feature/data-imports/README.md) · [Layout Data7 e relatório de erros](feature/data-imports/data7.md)
- [Etiquetas de contatos e conversas](feature/contact-labels/README.md) · [Manutenção em lote](feature/contact-labels/maintenance.md)
- [Campanhas de WhatsApp](feature/whatsapp-campaigns/README.md)
- [Variáveis nas mensagens de automação](feature/automation-message-variables/README.md)
- [Origem da abertura em automações](feature/automation-opened-by/README.md)

### Atendimento e histórico

- [Atribuição ao próprio atendente](feature/assignme/assignme-implementation-plan.md) (plano)
- [Regras do fluxo de atendimento](feature/conversation-workflow-rules/README.md)
- [Busca de mensagens](feature/conversation-message-search/README.md)
- [Histórico único por canal](feature/conversation-single-history-per-channel/implementation-plan.md) (plano)
- [Indicador de não lidas no avatar](feature/conversation-unread-badge-on-contact-avatar/implementation-plan.md) (plano)
- [Migração de histórico entre caixas](feature/inbox-history-migration/README.md)
- [Relatórios de atendimento](feature/service-session-reports/implementation-plan.md) (plano)

### Mensagens e mídia

- [Estado do download de anexos](feature/attachment-download-state/README.md)
- [Retenção de anexos](feature/message-attachment-retention/README.md)
- [Biblioteca de mídia](feature/media-library/README.md)
- [Encaminhamento de mensagens](feature/message-forward/README.md)
- [Compartilhamento de contatos](feature/share-contact-card/README.md)
- [Captura de fotos pela webcam](feature/webcam-photo-capture/README.md)
- [Transcrição de áudio](feature/audio-transcription/audio-transcription-current-state.md) · [Ativação](feature/audio-transcription/enable-audio-transcriptions.md)

### Canais, integrações e notificações

- [Provedores de WhatsApp](feature/whatsapp-provider/README.md) · [Evolution API](feature/whatsapp-provider/evolution-api/README.md) · [Evolution Go](feature/whatsapp-provider/evolution-go/README.md)
- [Chamadas de WhatsApp](feature/whatsapp-voice/README.md) · [Configuração Wavoip](feature/whatsapp-voice/wavoip-provider/inbox-setup.md)
- [Conexão com o agente ChatGPT](feature/chatgpt-agent-connection/README.md)
- [Notificações pop-up](feature/popup-notifications/README.md)
- [Aplicativo web progressivo (PWA)](feature/pwa/README.md)

### Permissões e administração

- [Recursos Enterprise](feature/enterprise-enablement/enterprise-implementation-index.md)
- [Gerenciar caixas de entrada](feature/custom-role-inbox-manage-permission/implementation-plan.md) (plano)
- [Visualizar caixas de entrada](feature/custom-role-inbox-view-permission/implementation-plan.md) (plano)
- [Responder somente a conversas atribuídas](feature/custom-role-reply-assigned-only/implementation-plan.md) (plano)
- [Permissões de equipes](feature/custom-role-team-permission-normalization/implementation-plan.md) (plano)
- [Limpeza do cache de caixas ao sair](feature/inbox-cache-logout-invalidation/implementation-plan.md) (plano)
