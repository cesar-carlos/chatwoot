import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { newDraft } from '../interactiveDraft';
import {
  actionDraft,
  actionParams,
  validInteractiveAction,
  INTERACTIVE_ACTION,
} from '../automationInteractive';
import AutomationInteractiveInput from '../AutomationInteractiveInput.vue';
import actionQueryGenerator from 'dashboard/helper/actionQueryGenerator';
import { validateSingleAction } from 'dashboard/helper/validations';
import { WORKFLOW_ACTION_TYPES } from 'dashboard/routes/dashboard/settings/conversationRules/constants';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

describe('interactive automation actions', () => {
  it('does not offer the action in workflows whose backend does not support it', () => {
    expect(WORKFLOW_ACTION_TYPES.map(action => action.key)).not.toContain(
      INTERACTIVE_ACTION
    );
  });

  it('does not mutate saved poll options while editing the draft', () => {
    const params = [
      {
        content: 'Question',
        interactive: { type: 'poll', options: ['Yes', 'No'] },
      },
    ];
    const draft = actionDraft(params);
    draft.options[0] = 'Changed';
    expect(params[0].interactive.options).toEqual(['Yes', 'No']);
  });
  const fixtures = [
    {
      type: 'buttons',
      buttons: [{ type: 'reply', displayText: 'Sales', id: 'sales' }],
    },
    {
      type: 'list',
      buttonText: 'Open',
      sections: [
        { title: 'Support', rows: [{ title: 'Sales', rowId: 'sales' }] },
      ],
    },
    {
      type: 'carousel',
      cards: [
        {
          header: { imageUrl: 'https://example.org/a.png' },
          body: { text: 'Offer' },
        },
      ],
    },
    { type: 'poll', options: ['Yes', 'No'], maxAnswer: 2 },
  ];

  it.each(fixtures)(
    'preserves $type during editing and API serialization',
    interactive => {
      const params = [{ content: 'Choose', interactive }];
      const action = {
        action_name: INTERACTIVE_ACTION,
        action_params: actionParams(actionDraft(params)),
      };
      expect(actionQueryGenerator([action])[0].action_params).toEqual(params);
      expect(validInteractiveAction(params)).toBe(true);
      expect(validateSingleAction(action)).toBeNull();
    }
  );

  it('rejects incomplete and malformed actions', () => {
    expect(validInteractiveAction(actionParams(newDraft()))).toBe(false);
    expect(
      validInteractiveAction([
        { interactive: { type: 'carousel', cards: [null] } },
      ])
    ).toBe(false);
    expect(
      validateSingleAction({
        action_name: INTERACTIVE_ACTION,
        action_params: [],
      })
    ).toBe('ACTION_PARAMETERS_REQUIRED');
  });

  it('updates structured parameters when fields change and resets when the action changes', async () => {
    const wrapper = mount(AutomationInteractiveInput, {
      props: { modelValue: [{ content: 'Choose', interactive: fixtures[3] }] },
      global: { stubs: { InteractiveFields: true } },
    });
    wrapper
      .findComponent({ name: 'InteractiveFields' })
      .vm.$emit('update:modelValue', {
        ...actionDraft([{ content: 'Changed', interactive: fixtures[3] }]),
      });
    await nextTick();
    expect(wrapper.emitted('update:modelValue').at(-1)[0][0].content).toBe(
      'Changed'
    );
    await wrapper.setProps({ modelValue: [] });
    expect(
      wrapper.findComponent({ name: 'InteractiveFields' }).props('modelValue')
        .type
    ).toBe('buttons');
  });
});
