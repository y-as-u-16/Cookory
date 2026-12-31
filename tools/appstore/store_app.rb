require 'spaceship'

# App Store Connect に登録したアプリ。別のアプリへ写すときは IDENTIFIER を変える。
module StoreApp
  IDENTIFIER = 'com.egi-engineer.Cookory'.freeze

  def self.find
    Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.create(
      key_id: ENV.fetch('APP_STORE_CONNECT_KEY_ID'),
      issuer_id: ENV.fetch('APP_STORE_CONNECT_ISSUER_ID'),
      key: ENV.fetch('APP_STORE_CONNECT_API_KEY')
    )
    Spaceship::ConnectAPI::App.find(IDENTIFIER) || abort("アプリが見つかりません: #{IDENTIFIER}")
  end
end
