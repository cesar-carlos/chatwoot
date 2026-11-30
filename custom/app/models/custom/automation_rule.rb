# frozen_string_literal: true

module Custom::AutomationRule
  def self.prepended(base)
    base.validate :validate_evolution_go_interactive_actions
  end

  def actions_attributes
    super + [Custom::AutomationRules::InteractiveAction::NAME]
  end

  def conditions_attributes
    super + %w[opened_by]
  end

  private

  def validate_evolution_go_interactive_actions
    Array(actions).each do |action|
      next unless action.is_a?(Hash) && action['action_name'] == Custom::AutomationRules::InteractiveAction::NAME

      begin
        Custom::AutomationRules::InteractiveAction.validate!(action['action_params'])
      rescue Custom::Whatsapp::EvolutionGo::ApiError => e
        errors.add(:actions, e.message)
      end
    end
  end
end
