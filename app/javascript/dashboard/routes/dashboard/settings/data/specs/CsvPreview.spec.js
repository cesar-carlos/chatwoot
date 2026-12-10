import { mount } from '@vue/test-utils';
import CsvPreview from '../CsvPreview.vue';

const csv = contents =>
  new File([contents], 'contacts.csv', { type: 'text/csv' });

describe('CsvPreview', () => {
  it('previews five logical records and replaces them when a different file is selected', async () => {
    const file = csv(
      'name,email\n"Doe, Jane",a@example.com\n"Two\nlines",b@example.com\nC,c@example.com\nD,d@example.com\nE,e@example.com\nF,f@example.com'
    );
    const wrapper = mount(CsvPreview, {
      props: { file },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() => expect(wrapper.findAll('tbody tr')).toHaveLength(5));
    expect(wrapper.findAll('tbody tr')[0].text()).toContain('Doe, Jane');
    expect(wrapper.findAll('tbody tr')[1].text()).toContain('Two\nlines');
    expect(wrapper.text()).not.toContain('f@example.com');

    await wrapper.setProps({ file: csv('name\nReplacement') });
    await vi.waitFor(() => expect(wrapper.findAll('tbody tr')).toHaveLength(1));
    expect(wrapper.text()).toContain('Replacement');
    wrapper.unmount();
  });
});

describe('Data7 preview', () => {
  it('shows only the four mapped columns and completes loading', async () => {
    const wrapper = mount(CsvPreview, {
      props: {
        data7: true,
        file: csv(
          'Other;NomeCliente;Celular;Pais;EMail;\nSECRET;Example;66998765432;BR;;\n'
        ),
      },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() => expect(wrapper.findAll('tbody tr')).toHaveLength(1));
    expect(wrapper.findAll('th')).toHaveLength(4);
    expect(wrapper.text()).not.toContain('SECRET');
    wrapper.unmount();
  });

  it('reports missing required columns', async () => {
    const wrapper = mount(CsvPreview, {
      props: {
        data7: true,
        file: csv('NomeCliente;Celular\nExample;66998765432\n'),
      },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('DATA_IMPORTS.CSV.PREVIEW_ERROR')
    );
    wrapper.unmount();
  });
  it('hides shifted fields and defers recovery to the server', async () => {
    const wrapper = mount(CsvPreview, {
      props: {
        data7: true,
        file: csv(
          'NomeCliente;Celular;EMail;Pais\nExample;66998765432;one@example.com;two@example.com;BR\n'
        ),
      },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('DATA7.PREVIEW_SERVER_VALIDATION')
    );
    expect(wrapper.findAll('tbody tr')).toHaveLength(0);
    await wrapper.setProps({
      file: csv('NomeCliente;Celular;EMail;Pais\nExample;66998765432;;BR\n'),
    });
    await vi.waitFor(() => expect(wrapper.findAll('tbody tr')).toHaveLength(1));
    wrapper.unmount();
  });

  it('rejects duplicate required headers in the preview', async () => {
    const wrapper = mount(CsvPreview, {
      props: {
        data7: true,
        file: csv(
          'NomeCliente;Celular;EMail;Pais;Pais\nExample;66998765432;;BR;US\n'
        ),
      },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('DATA_IMPORTS.CSV.PREVIEW_ERROR')
    );
    expect(wrapper.findAll('tbody tr')).toHaveLength(0);
    wrapper.unmount();
  });
});

// FORK: Preview and server accept the same four delimiters.
describe('automatic separator preview', () => {
  [',', ';', '\t', '|'].forEach(separator => {
    [false, true].forEach(data7 => {
      it(`previews ${data7 ? 'Data7' : 'CSV'} using ${JSON.stringify(separator)}`, async () => {
        const columns = data7
          ? ['NomeCliente', 'Celular', 'Pais', 'EMail', 'Ignored']
          : ['name', 'phone_number', 'country', 'email', 'extra'];
        const encode = values =>
          values
            .map(value => `"${value.replaceAll('"', '""')}"`)
            .join(separator);
        const text =
          '\uFEFF' +
          encode(columns) +
          '\r\n' +
          encode([
            'Jane, |;\t Doe',
            '+5566998765432',
            'BR',
            'jane@example.com',
            'SECRET',
          ]) +
          '\r\n';
        const wrapper = mount(CsvPreview, {
          props: { file: csv(text), data7 },
          global: { mocks: { $t: key => key } },
        });
        await vi.waitFor(() =>
          expect(wrapper.findAll('tbody tr')).toHaveLength(1)
        );
        expect(wrapper.findAll('tbody td')[0].text()).toBe('Jane, |;\t Doe');
        expect(wrapper.findAll('tbody td')[3].text()).toBe('jane@example.com');
        if (data7) expect(wrapper.text()).not.toContain('SECRET');
        wrapper.unmount();
      });
    });
  });
  it('does not display an ambiguous mapping', async () => {
    const wrapper = mount(CsvPreview, {
      props: { file: csv('name,email;phone_number\nJane,a;b\n') },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('DATA_IMPORTS.CSV.PREVIEW_ERROR')
    );
    expect(wrapper.findAll('tbody tr')).toHaveLength(0);
    wrapper.unmount();
  });
});

describe('Data7 email header aliases', () => {
  [',', ';', '\t', '|'].forEach(separator => {
    it(`previews Email with ${JSON.stringify(separator)}`, async () => {
      const content = [
        ['NomeCliente', 'Celular', 'Pais', 'Email'],
        ['Example', '66998765432', 'BR', 'one@example.com'],
      ]
        .map(row => row.join(separator))
        .join('\n');
      const wrapper = mount(CsvPreview, {
        props: { file: csv(content), data7: true },
        global: { mocks: { $t: key => key } },
      });
      await vi.waitFor(() =>
        expect(wrapper.findAll('tbody tr')).toHaveLength(1)
      );
      expect(wrapper.text()).toContain('one@example.com');
      wrapper.unmount();
    });
  });
  it('rejects two aliases without exposing either email', async () => {
    const wrapper = mount(CsvPreview, {
      props: {
        data7: true,
        file: csv(
          'NomeCliente;Celular;Pais;Email;EMail\nExample;66998765432;BR;one@example.com;two@example.com'
        ),
      },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('DATA_IMPORTS.CSV.PREVIEW_ERROR')
    );
    expect(wrapper.findAll('tbody tr')).toHaveLength(0);
    wrapper.unmount();
  });
});

describe('Data7 row validation preview', () => {
  it('reports malformed row quotes as server validation instead of a missing header', async () => {
    const wrapper = mount(CsvPreview, {
      props: {
        data7: true,
        file: csv('NomeCliente;Celular;Pais;Email\n"unterminated'),
      },
      global: { mocks: { $t: key => key } },
    });
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('DATA7.PREVIEW_SERVER_VALIDATION')
    );
    expect(wrapper.findAll('tbody tr')).toHaveLength(0);
    wrapper.unmount();
  });
});
