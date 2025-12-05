class TwilioSmsService
  def initialize(account_sid:, auth_token:, from_phone_number:)
    @client = Twilio::REST::Client.new(account_sid, auth_token)
    @from_phone_number = from_phone_number
  end
  def send_sms(to_phone_number:, body:)
    @client.messages.create(
      from: @from_phone_number,
      to: to_phone_number,
      body: body
    )
  end


end