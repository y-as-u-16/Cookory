require_relative 'release_target'

# 公開前のバージョンに付いているビルドを差し替える。審査には出さない。
class BuildSelector
  def initialize(store:, out: $stdout)
    @store = store
    @out = out
  end

  def select(version_number, build_number)
    ReleaseTarget.validate!(version_number, build_number)
    target = ReleaseTarget.new(store: @store)
    version = target.version(version_number, states: ReleaseTarget::EDITABLE_STATES)
    build = target.build(build_number, version_number)

    @out.puts "バージョン: #{ReleaseTarget.describe([version])}"
    @out.puts "差し替え前のビルド: #{ReleaseTarget.build_name(version.build)}"
    return @out.puts("ビルド #{build_number} は、もう付いています。何も変えていません。") if version.build&.id == build.id

    @store.select_build(version_id: version.id, build_id: build.id)
    verify(version.id, build)
  end

  private

  def verify(version_id, build)
    attached = @store.version(version_id).build
    unless attached&.id == build.id
      raise ReleaseTarget::Failed, "差し替えを送りましたが、付いているビルドは #{ReleaseTarget.build_name(attached)} のままです。" \
                                   '数分待ってから check で確かめてください。'
    end

    @out.puts "差し替え後のビルド: #{attached.version}"
  end
end
