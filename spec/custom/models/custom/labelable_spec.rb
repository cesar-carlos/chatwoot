require 'rails_helper'

RSpec.describe Custom::Labelable do
  [:contact, :conversation].each do |factory|
    context "with a #{factory}" do
      let(:record) { create(factory) }

      it 'preserves intentional unsaved non-label attributes' do
        attribute, value = factory == :contact ? [:name, 'Updated name'] : [:priority, 'high']
        record.public_send("#{attribute}=", value)
        record.add_labels(['new'])
        expect(record.reload.public_send(attribute)).to eq(value)
        expect(record.label_list).to eq(['new'])
      end

      it 'preserves additions from independent stale instances' do
        first = record.class.find(record.id)
        second = record.class.find(record.id)
        first.label_list
        second.label_list
        first.add_labels(['first'])
        second.add_labels(['second'])
        expect(record.reload.label_list).to contain_exactly('first', 'second')
      end

      it 'removes only the intended labels and keeps a concurrent addition' do
        record.add_labels(['old'])
        stale = record.class.find(record.id)
        stale.label_list
        record.add_labels(['new'])
        stale.remove_labels(['old'])
        expect(record.reload.label_list).to eq(['new'])
      end

      it 'does not restore a concurrently removed label' do
        record.add_labels(['old'])
        stale = record.class.find(record.id)
        stale.label_list
        record.remove_labels(['old'])
        stale.add_labels(['new'])
        expect(record.reload.label_list).to eq(['new'])
      end
    end
  end
end
