import { Page } from '@playwright/test';

export type EvolutionFormData = {
  inboxName: string;
  baseUrl: string;
  apiKey: string;
  instanceName: string;
};

export class EvolutionInbox {
  constructor(private readonly page: Page) {}

  async navigate(accountId: string) {
    await this.page.goto(
      `/app/accounts/${accountId}/settings/inboxes/new/whatsapp?provider=evolution`
    );
  }

  // FORK: use the same accessible labels in English and Brazilian Portuguese.
  get inboxName() {
    return this.page.getByLabel(/^(Inbox Name|Nome da caixa de entrada)$/);
  }

  get baseUrl() {
    return this.page.getByLabel(/^(Evolution API URL|URL da Evolution API)$/);
  }

  get apiKey() {
    return this.page.getByLabel(/^(API Key|Chave da API)$/);
  }

  get instanceName() {
    return this.page.getByLabel(/^(Instance name|Nome da instância)$/);
  }

  get submitButton() {
    return this.page.getByRole('button', {
      name: /^(Create and show QR code|Criar e exibir QR code)$/,
    });
  }

  async fillForm(data: EvolutionFormData) {
    await this.inboxName.fill(data.inboxName);
    await this.baseUrl.fill(data.baseUrl);
    await this.apiKey.fill(data.apiKey);
    await this.instanceName.fill(data.instanceName);
  }

  getPageTitle() {
    return this.page.getByRole('heading', { name: 'Evolution API' });
  }

  getQrTitle() {
    return this.page.getByRole('heading', {
      name: /^(Scan QR code|Escanear QR code)$/,
    });
  }

  getQrImage() {
    return this.page.getByAltText(/^(WhatsApp QR code|QR code do WhatsApp)$/);
  }

  getErrorToast(message: string | RegExp) {
    return this.page.getByText(message);
  }
}
