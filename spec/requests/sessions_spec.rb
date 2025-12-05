require 'rails_helper'

RSpec.describe 'Sessions (Google token)', type: :request do
  describe 'POST /auth/google/token' do
    let(:url) { '/auth/google/token' }

    it 'returns 400 when token missing' do
      post url, params: {}
      expect(response).to have_http_status(:bad_request)
      expect(JSON.parse(response.body)['error']).to eq('Missing id_token')
    end

    it 'returns 401 when google token invalid' do
      allow(Net::HTTP).to receive(:get_response).and_return(instance_double(Net::HTTPServerError))
      post url, params: { token: 'invalid' }
      expect(response).to have_http_status(:unauthorized)
    end

    it 'creates or returns user and issues app JWT on valid token' do
      body = { 'email' => 'specuser@example.com', 'name' => 'Spec User', 'sub' => 'google-sub-123' }.to_json
      success_resp = instance_double(Net::HTTPSuccess, body: body)
      allow(Net::HTTP).to receive(:get_response).and_return(success_resp)

      post url, params: { token: 'valid-token' }

      expect(response).to have_http_status(:ok)
      data = JSON.parse(response.body)
      expect(data['token']).to be_present
      expect(data['email']).to eq('specuser@example.com')
    end
  end
end
