require 'spaceship'

# App Store Connect との通信。判断はせず、呼ぶ側の検査を通ったものだけを送る。
class StoreGateway
  PLATFORM = 'IOS'.freeze

  def initialize(app:, client: Spaceship::ConnectAPI)
    @app = app
    @client = client
  end

  def versions
    @app.get_app_store_versions(client: @client, filter: { platform: PLATFORM }, includes: 'build')
  end

  def version(id)
    Spaceship::ConnectAPI::AppStoreVersion.get(client: @client, app_store_version_id: id, includes: 'build')
  end

  def builds(number: nil)
    Spaceship::ConnectAPI::Build.all(client: @client, app_id: @app.id, build_number: number, platform: PLATFORM)
  end

  def submissions
    @app.get_review_submissions(client: @client, filter: { platform: PLATFORM })
  end

  def submission(id)
    Spaceship::ConnectAPI::ReviewSubmission.get(client: @client, review_submission_id: id)
  end

  def items(submission_id)
    Spaceship::ConnectAPI::ReviewSubmissionItem.all(
      client: @client, review_submission_id: submission_id, includes: 'appStoreVersion'
    )
  end

  def select_build(version_id:, build_id:)
    @client.patch_app_store_version_with_build(app_store_version_id: version_id, build_id: build_id)
  end

  def create_submission
    @app.create_review_submission(client: @client, platform: PLATFORM)
  end

  def add_version(submission_id:, version_id:)
    @client.post_review_submission_item(review_submission_id: submission_id, app_store_version_id: version_id)
  end

  # spaceship には、項目を「解決済み」にするメソッドが無い。
  # https://developer.apple.com/documentation/appstoreconnectapi/patch-v1-reviewsubmissionitems-_id_
  def resolve_item(item_id)
    body = { data: { type: 'reviewSubmissionItems', id: item_id, attributes: { resolved: true } } }
    @client.client.tunes_request_client.patch("v1/reviewSubmissionItems/#{item_id}", body)
  end

  def submit(submission_id)
    @client.patch_review_submission(review_submission_id: submission_id, attributes: { submitted: true })
  end
end
