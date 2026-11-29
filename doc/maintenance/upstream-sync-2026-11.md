# Sincronização upstream — novembro de 2026

## Escopo e referências

- Base do fork: `origin/main` em `b213933677bde482423bc02d371c5c28e14dee97`.
- Upstream integrado: `upstream/develop` em `06e6bf2bd041ae6e2fa5236b1c87d8ce349c92a0`, versão 4.20.2 com a correção posterior de serialização de mensagens assinadas/criptografadas.
- `origin/develop` sincronizado por fast-forward para a mesma referência oficial. Nenhuma customização foi publicada nessa branch.
- Integração local: `codex/sync-develop-4.20.2`, worktree `local/sync-develop-4.20.2`.
- As alterações locais anteriores de Evolution Go e das rules foram preservadas nos commits `5a320e972` e `fbd8f425a` antes do merge. Os worktrees originais permanecem separados.
- Esta atividade não atualiza a `main`, não implanta serviços e não executa migrações em produção.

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
