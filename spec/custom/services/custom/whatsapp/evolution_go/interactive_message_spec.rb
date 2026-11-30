# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::InteractiveMessage do
  let(:reply) { { type: 'reply', displayText: 'Choose', id: 'choice' } }
  let(:link) { { type: 'url', displayText: 'Website', url: 'https://example.org' } }
  let(:card) { { body: { text: 'Offer' } } }

  def validate(data)
    described_class.new(content: 'Choose an option', data: data).validate!
  end

  it 'accepts media-free cards and keeps native body objects' do
    expect(validate(type: 'carousel', cards: [card]).payload[:cards]).to eq([card.with_indifferent_access])
  end

  it 'accepts link, call and copy together' do
    buttons = [link, { type: 'call', displayText: 'Call', phoneNumber: '+5511999999999' },
               { type: 'copy', displayText: 'Copy', copyCode: 'SAVE20' }]
    expect(validate(type: 'buttons', buttons: buttons).payload[:buttons].length).to eq(3)
  end

  it 'keeps sections and row IDs in lists' do
    sections = [{ title: 'Support', rows: [{ title: 'Sales', rowId: 'sales' }] }]
    expect(validate(type: 'list', buttonText: 'Open', sections: sections).payload[:sections]).to eq(sections.map(&:with_indifferent_access))
  end

  it 'accepts a poll with multiple selected answers' do
    expect(validate(type: 'poll', options: %w[Morning Evening], maxAnswer: 2).payload).to include('maxAnswer' => 2)
  end

  [nil, [], 'buttons', {}, { type: 'pix' }, { type: 'buttons', buttons: [] },
   { type: 'buttons', buttons: ['bad'] }, { type: 'poll', options: ['Only'] },
   { type: 'poll', options: %w[Same Same] }, { type: 'poll', options: %w[A B], maxAnswer: '2' },
   { type: 'poll', options: %w[A B], maxAnswer: 3 }, { type: 'poll', options: %w[A B], maxAnswer: false },
   { type: 'carousel', cards: [] }, { type: 'carousel', cards: [nil] },
   { type: 'carousel', cards: [{ body: 'old example' }] }].each do |data|
    it "rejects malformed input #{data.inspect}" do
      expect { validate(data) }.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError)
    end
  end

  it 'rejects recipient injection into provider metadata' do
    expect { validate(type: 'buttons', buttons: [reply], number: 'another-recipient') }
      .to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /unsupported fields/)
  end

  it 'rejects mixed quick replies and CTA buttons' do
    expect { validate(type: 'buttons', buttons: [reply, link]) }.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /cannot be mixed/)
  end

  it 'rejects more than three reply buttons' do
    buttons = Array.new(4) { |index| reply.merge(id: index.to_s) }
    expect { validate(type: 'buttons', buttons: buttons) }.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /at most 3/)
  end

  it 'rejects duplicate reply IDs' do
    expect { validate(type: 'buttons', buttons: [reply, reply]) }.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /unique/)
  end

  it 'rejects a button with the wrong target field' do
    expect do
      validate(type: 'buttons', buttons: [link.merge(id: 'other')])
    end.to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /another button type/)
  end

  it 'rejects an unsafe link scheme' do
    expect { validate(type: 'buttons', buttons: [link.merge(url: 'javascript:alert(1)')]) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /HTTP/)
  end

  it 'rejects credentials in media URLs' do
    expect { validate(type: 'carousel', cards: [card.merge(header: { imageUrl: 'https://user:pass@example.org/a.png' })]) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /credentials/)
  end

  it 'rejects combined image and video media' do
    expect { validate(type: 'carousel', cards: [card.merge(header: { imageUrl: 'https://example.org/a.png', videoUrl: 'https://example.org/a.mp4' })]) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /both image and video/)
  end

  it 'rejects mixed actions inside a carousel card' do
    expect { validate(type: 'carousel', cards: [card.merge(buttons: [reply, link])]) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /cannot be mixed/)
  end

  it 'rejects duplicate row IDs across sections' do
    section = { title: 'Support', rows: [{ title: 'Sales', rowId: 'sales' }] }
    expect { validate(type: 'list', buttonText: 'Open', sections: [section, section]) }
      .to raise_error(Custom::Whatsapp::EvolutionGo::ApiError, /unique/)
  end
end
