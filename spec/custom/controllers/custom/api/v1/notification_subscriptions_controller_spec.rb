require 'rails_helper'

RSpec.describe 'Custom notification subscription deletion', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }

  it 'removes a browser push subscription owned by the authenticated user' do
    subscription = create(
      :notification_subscription,
      :browser_push,
      user: agent,
      identifier: 'https://fcm.googleapis.com/fcm/send/current-user',
      subscription_attributes: {
        endpoint: 'https://fcm.googleapis.com/fcm/send/current-user',
        p256dh: 'p256dh',
        auth: 'auth'
      }
    )

    delete '/api/v1/notification_subscriptions',
           params: { endpoint: subscription.identifier },
           headers: headers,
           as: :json

    expect(response).to have_http_status(:ok)
    expect { subscription.reload }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it 'does not remove a browser push subscription owned by another user' do
    other_user = create(:user, account: account, role: :agent)
    subscription = create(
      :notification_subscription,
      :browser_push,
      user: other_user,
      identifier: 'https://fcm.googleapis.com/fcm/send/other-user',
      subscription_attributes: {
        endpoint: 'https://fcm.googleapis.com/fcm/send/other-user',
        p256dh: 'p256dh',
        auth: 'auth'
      }
    )

    delete '/api/v1/notification_subscriptions',
           params: { endpoint: subscription.identifier },
           headers: headers,
           as: :json

    expect(response).to have_http_status(:ok)
    expect { subscription.reload }.not_to raise_error
  end

  it 'removes an FCM device whose identifier starts with voip: without touching a different phone' do
    other_phone = create(:notification_subscription, :fcm, user: agent, identifier: 'phone')
    subscription = create(
      :notification_subscription,
      :fcm,
      user: agent,
      identifier: 'voip:phone',
      subscription_attributes: {
        device_id: 'voip:phone',
        push_token: 'fcm-token'
      }
    )

    delete '/api/v1/notification_subscriptions',
           params: { push_token: 'fcm-token' },
           headers: headers,
           as: :json

    expect(response).to have_http_status(:ok)
    expect { subscription.reload }.to raise_error(ActiveRecord::RecordNotFound)
    expect(NotificationSubscription.exists?(other_phone.id)).to be(true)
  end

  it 'rejects a deletion without a supported identifier' do
    delete '/api/v1/notification_subscriptions', headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('Provide exactly one of endpoint or push_token')
  end

  it 'rejects an ambiguous deletion request' do
    delete '/api/v1/notification_subscriptions',
           params: {
             endpoint: 'https://fcm.googleapis.com/fcm/send/current-user',
             push_token: 'fcm-token'
           },
           headers: headers,
           as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('Provide exactly one of endpoint or push_token')
  end

  it 'rejects a non-scalar endpoint' do
    delete '/api/v1/notification_subscriptions',
           params: { endpoint: ['https://fcm.googleapis.com/fcm/send/device'] },
           headers: headers,
           as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('Provide exactly one of endpoint or push_token')
  end
end
