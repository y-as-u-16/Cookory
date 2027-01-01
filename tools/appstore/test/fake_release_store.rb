# StoreGateway の代わり。書き込みを writes に記録し、差し戻しや途中の失敗を再現する。
class FakeReleaseStore
  Build = Struct.new(:id, :app_version, :version, :processing_state, :expired, :uses_non_exempt_encryption, keyword_init: true)
  Version = Struct.new(:id, :version_string, :app_version_state, :release_type, :build, keyword_init: true)
  Submission = Struct.new(:id, :state, keyword_init: true)
  Item = Struct.new(:id, :state, :app_store_version, keyword_init: true)

  attr_reader :writes, :items_by_submission
  attr_accessor :versions_data, :builds_data, :submissions_data, :fail_on, :ignore, :before_final_check, :before_submission_check

  def initialize
    @writes = []
    @builds_data = [build('45'), build('46')]
    @versions_data = [
      Version.new(id: 'v-1.0.0', version_string: '1.0.0', app_version_state: 'READY_FOR_DISTRIBUTION', build: build('9', app_version: '1.0.0')),
      Version.new(id: 'v-1.1.0', version_string: '1.1.0', app_version_state: 'PREPARE_FOR_SUBMISSION',
                  release_type: 'AFTER_APPROVAL', build: @builds_data.first)
    ]
    @submissions_data = []
    @items_by_submission = {}
  end

  def build(number, app_version: '1.1.0', **attributes)
    Build.new(id: "b-#{app_version}-#{number}", app_version: app_version, version: number, processing_state: 'VALID',
              expired: false, uses_non_exempt_encryption: false, **attributes)
  end

  def target
    versions_data.find { |version| version.version_string == '1.1.0' }
  end

  def attach(number)
    target.build = builds_data.find { |build| build.version == number }
  end

  def add_submission(state, item_states = [], version: target)
    submission = Submission.new(id: "s#{submissions_data.size + 1}", state: state)
    submissions_data << submission
    items_by_submission[submission.id] = item_states.each_with_index.map do |item_state, index|
      Item.new(id: "#{submission.id}-i#{index + 1}", state: item_state, app_store_version: version)
    end
    submission
  end

  # Apple に差し戻された 1.1.0。前の提出が未解決で残っている。
  def reject!
    target.app_version_state = 'REJECTED'
    add_submission('UNRESOLVED_ISSUES', ['REJECTED'])
  end

  def versions = read(:versions) { versions_data.map(&:dup) }

  def version(id)
    before_final_check&.call(self)
    read(:version) { versions_data.find { |version| version.id == id }.dup }
  end

  def builds(number: nil)
    read(:builds) { builds_data.select { |build| number.nil? || build.version == number } }
  end

  def submissions = read(:submissions) { submissions_data.map(&:dup) }

  def submission(id)
    before_submission_check&.call(self)
    read(:submission) { find_submission(id).dup }
  end

  def items(submission_id) = read(:items) { items_by_submission.fetch(submission_id).map(&:dup) }

  def select_build(version_id:, build_id:)
    write(:select_build, version_id, build_id) do
      versions_data.find { |version| version.id == version_id }.build = builds_data.find { |build| build.id == build_id }
    end
  end

  def create_submission
    created = nil
    write(:create_submission) { created = add_submission('READY_FOR_REVIEW') }
    created
  end

  def add_version(submission_id:, version_id:)
    write(:add_version, submission_id, version_id) do
      version = versions_data.find { |candidate| candidate.id == version_id }
      version.app_version_state = 'READY_FOR_REVIEW'
      items_by_submission[submission_id] << Item.new(id: 'new-item', state: 'READY_FOR_REVIEW', app_store_version: version)
    end
  end

  def resolve_item(item_id)
    write(:resolve_item, item_id) do
      item = items_by_submission.values.flatten.find { |candidate| candidate.id == item_id }
      raise 'Item can only be resolved when it is in REJECTED state.' unless item.state == 'REJECTED'

      item.state = 'READY_FOR_REVIEW'
    end
  end

  def submit(submission_id)
    write(:submit, submission_id) do
      find_submission(submission_id).state = 'WAITING_FOR_REVIEW'
      items_by_submission[submission_id].each { |item| item.app_store_version&.app_version_state = 'WAITING_FOR_REVIEW' }
    end
  end

  private

  def find_submission(id) = submissions_data.find { |submission| submission.id == id }

  def read(name)
    raise 'network error' if fail_on == name

    yield
  end

  def write(name, *arguments)
    raise 'network error' if fail_on == name

    writes << [name, *arguments]
    yield unless ignore == name
  end
end
