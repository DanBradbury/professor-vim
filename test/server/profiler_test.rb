ENV["RACK_ENV"] = "test"
require "minitest/autorun"
require "rack/test"
require "tmpdir"
require_relative "../../server"

class ProfilerTest < Minitest::Test
  include Rack::Test::Methods

  def app
    Profiler
  end

  def setup
    @dir = Dir.mktmpdir
    Profiler.set :database, File.join(@dir, "test.db")
    ProfileDatabase.setup(Profiler.database)
    header "Host", "localhost:4567"
    header "X-Professor-Vim", "1"
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def upload(text)
    file = Rack::Test::UploadedFile.new(StringIO.new(text), "text/plain", original_filename: "../../profile.log")
    post "/upload", file: file
  end

  def test_import_escape_filter_and_clear
    upload <<~LOG
      FUNCTION  <img onerror=oops>()
          Defined: <script>evil()</script>:1
      Called 1 time
      Total time:   0.000001
       Self time:   0.000001

      count  total (s)  self (s)
          1          let x = '<svg onload=oops>'
    LOG
    assert last_response.ok?, last_response.body
    get "/?session=1"
    assert last_response.ok?, last_response.body
    %w[img script svg].each { |tag| assert_includes last_response.body, "&lt;#{tag}" }
    refute_match(/<img |<script>evil|<svg |innerHTML/, last_response.body)
    post "/clear"
    assert last_response.ok?, last_response.body
    get "/"
    refute_includes last_response.body, "oops"
  end

  def test_bad_uploads
    post "/upload", file: "bogus"
    assert_equal 400, last_response.status
    upload "FUNCTION  malformed"
    assert_equal 422, last_response.status
    get "/"
    refute_includes last_response.body, "Session 1"
  end

  def test_rejects_untrusted_requests_before_parsing
    env = {"HTTP_HOST" => "localhost", "HTTP_X_PROFESSOR_VIM" => "1", "REQUEST_METHOD" => "POST"}
    assert_equal 411, app.call(env).first
    assert_equal 413, app.call(env.merge("CONTENT_LENGTH" => (LocalRequests::LIMIT + 1).to_s)).first
    header "Origin", "https://example.com"
    post "/clear"
    assert_equal 403, last_response.status
    header "Origin", nil
    header "X-Professor-Vim", nil
    post "/upload"
    assert_equal 403, last_response.status
    header "Host", "example.com"
    get "/"
    assert_equal 403, last_response.status
  end
end
