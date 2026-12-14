# Preparação do ambiente

[Catálogo de scripts](../README.md) · [Comandos de desenvolvimento](../../../.cursor/rules/chatwoot-dev-commands.mdc)

## Desenvolvimento em Linux ou WSL 2

Execute os comandos na raiz da sua cópia de trabalho. Confira [Ruby](../../../.ruby-version) (3.4.13), [Node](../../../.nvmrc) (24.22.1) e o campo `packageManager` do [package.json](../../../package.json) (pnpm 10.2.0). Prepare PostgreSQL com pgvector e Redis locais.

```bash
eval "$(rbenv init -)"
rbenv install -s "$(cat .ruby-version)"
ruby -v
node -v
pnpm -v
```

Depois de confirmar as versões e instalar o Bundler, prepare as dependências e preserve qualquer configuração existente.

```bash
eval "$(rbenv init -)"
bundle install && pnpm install
test -e .env || cp .env.example .env
```

Revise o `.env` antes de preparar o banco. Use bancos de desenvolvimento e teste exclusivos por worktree, portas próprias para Rails e Vite e uma instância ou namespace Redis separado. Verifique também o armazenamento e as integrações externas.

```bash
eval "$(rbenv init -)"
RAILS_ENV=development bundle exec rails db:prepare
```

Para iniciar os processos de [Procfile.dev](../../../Procfile.dev), use `pnpm dev` com Overmind ou `pnpm run start:dev` com Foreman.

### Limitações de dev.sh

O [script auxiliar](dev.sh) seleciona Ruby 3.4.4 globalmente, cria `chatwoot_dev` e `chatwoot_test` e calcula o diretório de instalação como `doc/scripts`. Ele informa autenticação peer sem editar o `pg_hba.conf`. Confira a conexão com o usuário local e execute a instalação manual acima a partir da raiz.

## Produção nativa

O [setup de produção](production.sh) exige root e prepara o Ubuntu para Puma e Sidekiq via systemd. Ele fixa Ruby 3.4.4 e grava um modelo com segredos no diretório de destino. Siga o [procedimento de instalação do fork](../production/README.md#fluxo-completo-de-instalação), inclusive a preparação da pasta e a seleção da versão do Ruby.

Para o ambiente em containers, consulte o [guia do Compose](../production/README.md#migração-do-fork-para-containers).
