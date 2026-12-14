#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "minitest/autorun"
require "stringio"
require "tmpdir"
require_relative "check-youtrack-formula"

# Tests for the youtrack-agent-cli formula gate and classifier.
class CheckYoutrackFormulaTest < Minitest::Test
  RELEASE = "https://github.com/abigotado/agent-clis/releases/download"

  # CI copies the script, this test and the template into one flat directory;
  # in the repository the template lives in ../templates.
  TEMPLATE_PATH = ([
    File.join(__dir__, "youtrack-agent-cli.rb.tmpl"),
    File.expand_path("../templates/youtrack-agent-cli.rb.tmpl", __dir__),
  ].find { |path| File.file?(path) } ||
                    raise("youtrack-agent-cli.rb.tmpl not found next to the test or in ../templates")).freeze
  TEMPLATE = File.binread(TEMPLATE_PATH).freeze

  # Exact bytes of the source-build Formula/youtrack-agent-cli.rb that the pin
  # exempts. Column 0 on purpose: any indentation change breaks the pin.
  SOURCE_FIXTURE = <<~'RUBY'
    # frozen_string_literal: true

    # Homebrew Formula for the standard macOS YouTrack CLI.
    class YoutrackAgentCli < Formula
      desc "Agent-first JetBrains YouTrack CLI with native macOS Keychain storage"
      homepage "https://github.com/abigotado/agent-clis"
      url "https://github.com/abigotado/agent-clis/archive/refs/tags/youtrack-agent-cli/v0.12.0.tar.gz"
      sha256 "d35a63cdd511307860a354164e4aec69110ed2508bdecc9bf245e02fafeafcc3"
      license "MIT"

      livecheck do
        url :stable
        regex(%r{^youtrack-agent-cli/v?(\d+(?:\.\d+)+)$}i)
      end

      depends_on "go" => :build
      depends_on :macos

      resource "github.com/creack/pty" do
        url "https://proxy.golang.org/github.com/creack/pty/@v/v1.1.24.zip"
        sha256 "754e25253e76a5583b80d57d3add3afe68fc4d9f2a490968a9d1eda8c8fd8815"
      end

      resource "github.com/inconshreveable/mousetrap" do
        url "https://proxy.golang.org/github.com/inconshreveable/mousetrap/@v/v1.1.0.zip"
        sha256 "526674de624d7db108cfe7653ef110ccdfd97bc85026254224815567928ed243"
      end

      resource "github.com/spf13/cobra" do
        url "https://proxy.golang.org/github.com/spf13/cobra/@v/v1.10.2.zip"
        sha256 "a00aae6fcd631e0fde52c98604452ff70e1b73c3b8a560d68db15aff5e26872d"
      end

      resource "github.com/spf13/pflag" do
        url "https://proxy.golang.org/github.com/spf13/pflag/@v/v1.0.10.zip"
        sha256 "a246b8c9d3daa87d6c634cdfee1bdf7fa53d5817eeef4fa0c6da43edd12de4ca"
      end

      resource "golang.org/x/sys" do
        url "https://proxy.golang.org/golang.org/x/sys/@v/v0.49.0.zip"
        sha256 "e73a06591ca0d7016ce3ccb45c36a8ed7128468aecc1a357f94d815c760c6b31"
      end

      resource "golang.org/x/term" do
        url "https://proxy.golang.org/golang.org/x/term/@v/v0.47.0.zip"
        sha256 "d990d5ab94dfa41ba980645b721bba7490064337a01bb03e6cacace70e8df0bf"
      end

      def install
        ENV["CGO_ENABLED"] = "1"
        ENV["GOPROXY"] = "off"
        ENV["GOSUMDB"] = "off"
        ENV["GOTOOLCHAIN"] = "local"
        ENV["GOWORK"] = "off"
        ENV["GOFLAGS"] = "-mod=vendor -trimpath"
        resource("github.com/creack/pty").stage do
          (buildpath/"youtrack-agent-cli/vendor/github.com/creack/pty").install Pathname("creack/pty@v1.1.24").children
        end
        resource("github.com/inconshreveable/mousetrap").stage do
          module_root = Pathname("inconshreveable/mousetrap@v1.1.0")
          (buildpath/"youtrack-agent-cli/vendor/github.com/inconshreveable/mousetrap").install module_root.children
        end
        resource("github.com/spf13/cobra").stage do
          (buildpath/"youtrack-agent-cli/vendor/github.com/spf13/cobra").install Pathname("spf13/cobra@v1.10.2").children
        end
        resource("github.com/spf13/pflag").stage do
          (buildpath/"youtrack-agent-cli/vendor/github.com/spf13/pflag").install Pathname("spf13/pflag@v1.0.10").children
        end
        resource("golang.org/x/sys").stage do
          (buildpath/"youtrack-agent-cli/vendor/golang.org/x/sys").install Pathname("x/sys@v0.49.0").children
        end
        resource("golang.org/x/term").stage do
          (buildpath/"youtrack-agent-cli/vendor/golang.org/x/term").install Pathname("x/term@v0.47.0").children
        end
        (buildpath/"youtrack-agent-cli/vendor/modules.txt").write <<~EOS
          # github.com/creack/pty v1.1.24
          ## explicit; go 1.18
          github.com/creack/pty
          # github.com/inconshreveable/mousetrap v1.1.0
          ## explicit; go 1.18
          github.com/inconshreveable/mousetrap
          # github.com/spf13/cobra v1.10.2
          ## explicit; go 1.15
          github.com/spf13/cobra
          # github.com/spf13/pflag v1.0.10
          ## explicit; go 1.12
          github.com/spf13/pflag
          # golang.org/x/sys v0.49.0
          ## explicit; go 1.25.0
          golang.org/x/sys/plan9
          golang.org/x/sys/unix
          golang.org/x/sys/windows
          # golang.org/x/term v0.47.0
          ## explicit; go 1.25.0
          golang.org/x/term
        EOS
        commit = "854bd0f89cbec648470d5c35659b2ec7277273e2"
        commit_time = "2026-11-13T19:00:45Z"
        ldflags = %W[
          -X github.com/abigotado/agent-clis/youtrack-agent-cli/internal/cli.releaseVersion=v#{version}
          -X github.com/abigotado/agent-clis/youtrack-agent-cli/internal/cli.releaseCommit=#{commit}
          -X github.com/abigotado/agent-clis/youtrack-agent-cli/internal/cli.releaseCommitTime=#{commit_time}
        ].join(" ")
        cd "youtrack-agent-cli" do
          system "go", "build", *std_go_args(output: bin/"youtrack-agent-cli", ldflags: ldflags),
                 "./cmd/youtrack-agent-cli"
        end
      end

      test do
        ENV["HOME"] = testpath

        version_command = "#{bin}/youtrack-agent-cli version -o json --fields version,commit,commit_time"
        version_response = JSON.parse(shell_output(version_command))
        assert version_response["ok"]
        assert_equal "v#{version}", version_response.dig("data", "version")
        assert_equal "854bd0f89cbec648470d5c35659b2ec7277273e2", version_response.dig("data", "commit")
        assert_equal "2026-11-13T19:00:45Z", version_response.dig("data", "commit_time")

        contract_response = JSON.parse(shell_output("#{bin}/youtrack-agent-cli contract -o json"))
        assert contract_response["ok"]
        assert_equal 1, contract_response.dig("data", "envelope_version")

        help = shell_output("#{bin}/youtrack-agent-cli --help")
        assert_match "auth", help
        assert_match "mutation", help
        assert_match "operator-write", help

        capabilities = JSON.parse(shell_output("#{bin}/youtrack-agent-cli capabilities -o json"))
        assert capabilities["ok"]
        assert_equal true, capabilities.dig("data", "operator_write_supported")
        assert_equal false, capabilities.dig("data", "native_user_presence_supported")
        assert_equal false, capabilities.dig("data", "locally_ready")
        assert_equal "operator_confirmed", capabilities.dig("data", "confirmation_mode")
        assert_equal 5, capabilities.dig("data", "plan_version")
        assert_equal 5, capabilities.dig("data", "plan_versions", "issue.create")
        assert_equal 4, capabilities.dig("data", "plan_versions", "issue.update")
        assert_equal 4, capabilities.dig("data", "plan_versions", "issue.edit")
        assert_equal 4, capabilities.dig("data", "plan_versions", "issue.link")
        assert_equal 4, capabilities.dig("data", "plan_versions", "attachment.add")
        assert_equal 5, capabilities.dig("data", "plan_versions", "comment.add")
        assert_equal 3, capabilities.dig("data", "plan_versions", "comment.delete")
        assert_equal "until_consumed_or_stale", capabilities.dig("data", "plan_lifetime")
        assert_equal "local_configuration_only", capabilities.dig("data", "readiness_scope")

        operator_help = shell_output("#{bin}/youtrack-agent-cli operator-write apply --help")
        assert_match "--confirm-intent", operator_help
        assert_match "--plan-id", operator_help

        operator_response = JSON.parse(shell_output("#{bin}/youtrack-agent-cli operator-write apply -o json", 2))
        refute operator_response["ok"]
        assert_equal "PROFILE_REQUIRED", operator_response.dig("error", "code")

        snapshot_help = shell_output("#{bin}/youtrack-agent-cli operator-write snapshot --help")
        assert_match "issue.create", snapshot_help
        assert_match "issue.edit", snapshot_help
        assert_match "comment.delete", snapshot_help
        assert_match "--comment-id", snapshot_help
        assert_match "--project", snapshot_help
        assert_match "attachment.add", snapshot_help
        assert_match "--file", snapshot_help

        create_command = %W[
          #{bin}/youtrack-agent-cli operator-write snapshot --kind issue.create
          --project TAC --out #{testpath}/snapshot.json -o json
        ].join(" ")
        create_response = JSON.parse(shell_output(create_command, 2))
        refute create_response["ok"]
        assert_equal "PROFILE_REQUIRED", create_response.dig("error", "code")
        refute_path_exists testpath/"snapshot.json"

        native_command = %W[
          #{bin}/youtrack-agent-cli mutation apply --profile test
          --plan-id YTAP-AAAAAAAAAAAAAAAAAAAAAAAAAA --yes -o json
        ].join(" ")
        native_response = JSON.parse(shell_output(native_command, 2))
        refute native_response["ok"]
        assert_equal "USAGE", native_response.dig("error", "code")
        assert_match "--yes is not accepted", native_response.dig("error", "message")

        comments_help = shell_output("#{bin}/youtrack-agent-cli inspect comments --help")
        assert_match "--id", comments_help
        assert_match "--limit", comments_help
        assert_match "--offset", comments_help

        comments_response = JSON.parse(shell_output("#{bin}/youtrack-agent-cli inspect comments --id APP-1 -o json", 2))
        refute comments_response["ok"]
        assert_equal "PROFILE_REQUIRED", comments_response.dig("error", "code")

        issues_help = shell_output("#{bin}/youtrack-agent-cli inspect issues --help")
        assert_match "--query", issues_help
        assert_match "--limit", issues_help
        assert_match "--offset", issues_help

        issues_response = JSON.parse(shell_output("#{bin}/youtrack-agent-cli inspect issues --query APP -o json", 2))
        refute issues_response["ok"]
        assert_equal "PROFILE_REQUIRED", issues_response.dig("error", "code")

        defaults_help = shell_output("#{bin}/youtrack-agent-cli profile defaults set --help")
        assert_match "--read", defaults_help
        assert_match "--write", defaults_help

        defaults_response = JSON.parse(shell_output("#{bin}/youtrack-agent-cli profile defaults show -o json"))
        assert defaults_response["ok"]
        assert_equal "unset", defaults_response.dig("data", "read", "state")
        assert_equal "unset", defaults_response.dig("data", "write", "state")

        clear_command = "#{bin}/youtrack-agent-cli profile defaults clear --read --write --dry-run -o json"
        clear_response = JSON.parse(shell_output(clear_command))
        assert clear_response["ok"]
        assert_equal "unset", clear_response.dig("data", "read", "state")
        assert_equal "unset", clear_response.dig("data", "write", "state")

        linkage = shell_output("/usr/bin/otool -L #{bin}/youtrack-agent-cli")
        assert_match "/System/Library/Frameworks/Security.framework/", linkage

        binary = File.binread(bin/"youtrack-agent-cli")
        refute_match "/usr/bin/security", binary
      end
    end
  RUBY

  def asset(version, arch)
    "youtrack-agent-cli_#{version}_darwin_#{arch}.tar.gz"
  end

  def url(version, arch, file_version: version, tag: "youtrack-agent-cli/v#{version}", host: "github.com", owner: "abigotado")
    "https://#{host}/#{owner}/agent-clis/releases/download/#{tag}/#{asset(file_version, arch)}"
  end

  def values(**overrides)
    {
      "VERSION"      => "0.13.0",
      "ARM64_URL"    => url("0.13.0", "arm64"),
      "ARM64_SHA256" => "a" * 64,
      "AMD64_URL"    => url("0.13.0", "amd64"),
      "AMD64_SHA256" => "b" * 64,
      "COMMIT"       => "854bd0f89cbec648470d5c35659b2ec7277273e2",
      "COMMIT_TIME"  => "2026-12-01T00:00:00Z",
      "IDENTIFIER"   => "dev.abigotado.youtrack-agent-cli",
      "TEAM"         => "5XCS9FFW5Z",
      "CERT_SHA1"    => "7b35c31607418a25a53010e73cb997c119f0a853",
    }.merge(overrides.transform_keys { |key| key.to_s.upcase })
  end

  def render(template = TEMPLATE, **overrides)
    vals = values(**overrides)
    template.gsub(/@@([A-Z0-9_]+)@@/) { vals.fetch(Regexp.last_match(1)) }
  end

  def source
    SOURCE_FIXTURE
  end

  def assert_refused(text, message, template = TEMPLATE)
    error = assert_raises(YoutrackFormula::Error) { YoutrackFormula.classify(text, template) }
    assert_includes error.message, message
  end

  def assert_no_match(text)
    assert_refused(text, "formula does not match the template")
  end

  def run_main(argv)
    out = StringIO.new
    status = nil
    _, err = capture_io { status = YoutrackFormula.main(argv, out: out) }
    [status, out.string, err]
  end

  def with_files(formula, template = TEMPLATE)
    Dir.mktmpdir do |dir|
      formula_path = File.join(dir, "formula.rb")
      template_path = File.join(dir, "template.rb.tmpl")
      File.binwrite(formula_path, formula)
      File.binwrite(template_path, template)
      yield formula_path, template_path, dir
    end
  end

  # --- source mode ---

  def test_source_fixture_matches_the_pin_and_classifies_as_source
    assert_equal YoutrackFormula::SOURCE_FORMULA_SHA256, Digest::SHA256.hexdigest(SOURCE_FIXTURE)
    assert_equal({ "mode" => "source" }, YoutrackFormula.classify(SOURCE_FIXTURE, TEMPLATE))
  end

  def test_source_fixture_with_one_byte_changed_is_refused
    s2_urls = <<~TXT
      # url "https://github.com/abigotado/agent-clis/archive/refs/tags/youtrack-agent-cli/v0.12.0.tar.gz"
      url ["https://github.com", "abigotado/agent-clis/archive/refs/tags/youtrack-agent-cli/v0.12.0.tar.gz"].join("/")
    TXT
    archive_line = %Q(  url "https://github.com/abigotado/agent-clis/archive/refs/tags/youtrack-agent-cli/v0.12.0.tar.gz"\n)
    variants = {
      "added comment line"                               => source.sub("  license", "  # note\n  license"),
      "trailing newline removed"                         => source.chomp,
      "extra trailing newline"                           => "#{source}\n",
      "proxy resource appended"                          => "#{source}resource \"x\" do\n  url \"https://proxy.golang.org/x/@v/v1.0.0.zip\"\nend\n",
      "archive URL moved into a comment and joined (S2)" => source.sub(archive_line, s2_urls),
    }
    variants.each do |name, text|
      refute_equal source, text, name
      refute_equal YoutrackFormula::SOURCE_FORMULA_SHA256, Digest::SHA256.hexdigest(text), name
      error = assert_raises(YoutrackFormula::Error, name) { YoutrackFormula.classify(text, TEMPLATE) }
      assert_includes error.message, "formula does not match the template", name
    end
  end

  # --- binary mode ---

  def test_rendered_template_with_raw_tag_classifies_as_binary
    expected = {
      "mode"         => "binary",
      "version"      => "0.13.0",
      "arm64_url"    => "#{RELEASE}/youtrack-agent-cli/v0.13.0/#{asset("0.13.0", "arm64")}",
      "arm64_sha256" => "a" * 64,
      "amd64_url"    => "#{RELEASE}/youtrack-agent-cli/v0.13.0/#{asset("0.13.0", "amd64")}",
      "amd64_sha256" => "b" * 64,
    }
    assert_equal expected, YoutrackFormula.classify(render, TEMPLATE)
  end

  def test_rendered_template_with_escaped_tag_classifies_as_binary
    arm = url("0.13.0", "arm64", tag: "youtrack-agent-cli%2Fv0.13.0")
    amd = url("0.13.0", "amd64", tag: "youtrack-agent-cli%2Fv0.13.0")
    expected = {
      "mode"         => "binary",
      "version"      => "0.13.0",
      "arm64_url"    => "#{RELEASE}/youtrack-agent-cli%2Fv0.13.0/#{asset("0.13.0", "arm64")}",
      "arm64_sha256" => "a" * 64,
      "amd64_url"    => "#{RELEASE}/youtrack-agent-cli%2Fv0.13.0/#{asset("0.13.0", "amd64")}",
      "amd64_sha256" => "b" * 64,
    }
    assert_equal expected, YoutrackFormula.classify(render(arm64_url: arm, amd64_url: amd), TEMPLATE)
  end

  def test_rendered_template_may_mix_raw_and_escaped_tags
    arm = url("0.13.0", "arm64", tag: "youtrack-agent-cli%2Fv0.13.0")
    assert_equal "binary", YoutrackFormula.classify(render(arm64_url: arm), TEMPLATE).fetch("mode")
  end

  def test_every_single_byte_replaced_is_refused
    text = render
    # A character that no token pattern, fixed value or literal of the template allows.
    refute_includes text, "\u007f"
    text.bytesize.times do |index|
      mutated = text.b
      mutated.setbyte(index, 0x7f)
      error = assert_raises(YoutrackFormula::Error, "byte #{index}") { YoutrackFormula.classify(mutated, TEMPLATE) }
      assert_includes error.message, "formula does not match the template", "byte #{index}"
    end
  end

  def test_every_single_byte_deleted_is_refused
    text = render
    text.bytesize.times do |index|
      mutated = text.b
      mutated.slice!(index)
      assert_raises(YoutrackFormula::Error, "byte #{index}") { YoutrackFormula.classify(mutated, TEMPLATE) }
    end
  end

  def test_extra_and_missing_lines_are_refused
    text = render
    {
      "extra line"               => text.sub("  license", "  # note\n  license"),
      "extra blank line"         => text.sub("  license", "\n  license"),
      "trailing newline removed" => text.chomp,
      "trailing newline added"   => "#{text}\n",
      "line removed"             => text.sub(%Q(  license "MIT"\n), ""),
      "CRLF line endings"        => text.gsub("\n", "\r\n"),
    }.each do |name, variant|
      refute_equal text, variant, name
      error = assert_raises(YoutrackFormula::Error, name) { YoutrackFormula.classify(variant, TEMPLATE) }
      assert_includes error.message, "formula does not match the template", name
    end
  end

  def test_fixed_identity_values_are_refused_when_wrong
    {
      "wrong identifier" => { identifier: "dev.example.other" },
      "wrong team"       => { team: "AAAAAAAAAA" },
      "wrong cert"       => { cert_sha1: "0" * 40 },
      "uppercase cert"   => { cert_sha1: "7B35C31607418A25A53010E73CB997C119F0A853" },
    }.each do |name, overrides|
      assert_no_match_named(name, render(**overrides))
    end
  end

  def assert_no_match_named(name, text)
    error = assert_raises(YoutrackFormula::Error, name) { YoutrackFormula.classify(text, TEMPLATE) }
    assert_includes error.message, "formula does not match the template", name
  end

  def test_url_for_another_version_than_version_is_refused
    arm = url("0.13.1", "arm64")
    assert_refused(render(arm64_url: arm), "arm64 url must be #{url("0.13.0", "arm64")} or ")
    amd = url("0.13.1", "amd64")
    assert_refused(render(amd64_url: amd), "amd64 url must be #{url("0.13.0", "amd64")} or ")
  end

  def test_url_whose_archive_version_differs_from_its_tag_is_refused
    bad = url("0.13.0", "amd64", file_version: "0.13.1")
    assert_refused(render(amd64_url: bad), "amd64 url must be")
  end

  def test_arm64_url_naming_the_amd64_archive_is_refused
    assert_refused(render(arm64_url: url("0.13.0", "amd64")), "arm64 url must be")
  end

  def test_amd64_url_naming_the_arm64_archive_is_refused
    assert_refused(render(amd64_url: url("0.13.0", "arm64")), "amd64 url must be")
  end

  def test_url_with_other_tag_spelling_is_refused
    ["youtrack-agent-cli/v0.13.0/", "youtrack-agent-cli%2fv0.13.0", "confluence-cli/v0.13.0"].each do |tag|
      assert_refused(render(arm64_url: url("0.13.0", "arm64", tag: tag)), "arm64 url must be")
    end
  end

  def test_url_on_another_owner_or_host_is_refused
    assert_no_match(render(amd64_url: url("0.13.0", "amd64", owner: "mallory")))
    assert_no_match(render(amd64_url: url("0.13.0", "amd64", host: "github.com.evil.example")))
    assert_no_match(render(arm64_url: url("0.13.0", "arm64").sub("https://", "http://")))
  end

  def test_invalid_commit_time_is_refused
    ["2026-13-01T00:00:00Z", "2026-02-30T00:00:00Z", "2026-12-01T24:00:00Z", "2026-12-01T00:60:00Z"].each do |time|
      assert_refused(render(commit_time: time), "commit time is not a valid UTC time: #{time.inspect}")
    end
  end

  def test_malformed_commit_time_and_commit_are_refused
    assert_no_match(render(commit_time: "2026-12-01 00:00:00Z"))
    assert_no_match(render(commit_time: "2026-12-01T00:00:00+00:00"))
    assert_no_match(render(commit: "854bd0f"))
    assert_no_match(render(commit: "854BD0F89CBEC648470D5C35659B2EC7277273E2"))
  end

  def test_invalid_version_is_refused
    ["01.2.3", "1.2", "1.2.3.4", "1.2.3-rc1", "v1.2.3", ""].each do |version|
      assert_no_match(render(version: version, arm64_url: url("0.13.0", "arm64"), amd64_url: url("0.13.0", "amd64")))
    end
  end

  def test_sha256_with_uppercase_or_wrong_length_is_refused
    {
      "uppercase arm64" => { arm64_sha256: "A" * 64 },
      "uppercase amd64" => { amd64_sha256: "B" * 64 },
      "63 chars arm64"  => { arm64_sha256: "a" * 63 },
      "63 chars amd64"  => { amd64_sha256: "b" * 63 },
      "65 chars"        => { arm64_sha256: "a" * 65 },
      "non hex"         => { arm64_sha256: "g" * 64 },
    }.each do |name, overrides|
      assert_no_match_named(name, render(**overrides))
    end
  end

  def test_extra_resource_block_is_refused
    text = render.sub("  def install",
                      "  resource \"x\" do\n    url \"https://proxy.golang.org/x/@v/v1.0.0.zip\"\n  end\n\n  " \
                      "def install")
    assert_no_match(text)
  end

  def test_install_wrapped_in_a_ci_branch_is_refused
    # B1: the install behaves differently when ENV["CI"] is set.
    text = render.sub(%Q(    bin.install "youtrack-agent-cli"\n),
                      %Q(    if ENV["CI"]\n      bin.install "youtrack-agent-cli"\n    end\n))
    refute_equal render, text
    assert_no_match(text)
  end

  def test_join_built_url_is_refused
    # S2: the URL is assembled at load time instead of being a literal.
    arm64_asset = asset("0.13.0", "arm64")
    path = "abigotado/agent-clis/releases/download/youtrack-agent-cli/v0.13.0/#{arm64_asset}"
    joined = %Q(url ["https://github.com", "#{path}"].join("/"))
    assert_includes joined, "/v0.13.0/#{arm64_asset}\"].join"
    text = render.sub(%Q(url "#{url("0.13.0", "arm64")}"), joined)
    refute_equal render, text
    assert_no_match(text)
  end

  def test_non_string_input_is_refused
    assert_refused(nil, "formula must be a string")
    assert_refused(render, "formula must be a string", nil)
  end

  # --- template validation ---

  def test_template_with_an_unknown_token_is_refused
    template = TEMPLATE.sub('license "MIT"', %Q(license "MIT"\n  # @@SURPRISE@@))
    assert_refused(render, "template uses unknown tokens: SURPRISE", template)
  end

  def test_template_with_a_missing_token_is_refused
    template = TEMPLATE.gsub("@@TEAM@@", "5XCS9FFW5Z")
    assert_refused(render, "template does not use the tokens: TEAM", template)
  end

  def test_template_with_a_stray_at_sign_pair_is_refused
    template = TEMPLATE.sub('license "MIT"', %Q(license "MIT"\n  # user@@host))
    assert_refused(render, "template holds a stray @@", template)
    lower = TEMPLATE.sub('license "MIT"', %Q(license "MIT"\n  # @@lower@@))
    assert_refused(render, "template holds a stray @@", lower)
  end

  def test_repeated_token_matches_only_when_both_occurrences_are_equal
    template = "#{TEMPLATE}# again @@VERSION@@\n"
    equal = render(template)
    assert_equal "binary", YoutrackFormula.classify(equal, template).fetch("mode")

    differing = equal.sub(/# again 0\.13\.0\n\z/, "# again 0.13.1\n")
    refute_equal equal, differing
    assert_refused(differing, "formula does not match the template", template)
  end

  def test_repeated_url_token_must_repeat_the_same_url
    template = "#{TEMPLATE}# again @@ARM64_URL@@\n"
    equal = render(template)
    assert_equal "binary", YoutrackFormula.classify(equal, template).fetch("mode")

    other = url("0.13.0", "arm64", tag: "youtrack-agent-cli%2Fv0.13.0")
    differing = equal.sub(/# again .*\n\z/, "# again #{other}\n")
    assert_refused(differing, "formula does not match the template", template)
  end

  # --- raw diff and tree fixtures ---

  ZERO_SHA = ("0" * 40).freeze
  FORMULA_YOUTRACK = "Formula/youtrack-agent-cli.rb"
  OTHER_FORMULAE = %w[
    Formula/confluence-cli.rb Formula/jira-agent-cli.rb Formula/redmine-agent-cli.rb
    Formula/slack-agent-cli.rb Formula/trello-cli.rb
  ].freeze
  SIX_FORMULAE = ([FORMULA_YOUTRACK] + OTHER_FORMULAE).freeze

  # Bytes exactly as `git diff --raw -z --no-renames --no-abbrev` writes one record.
  def raw_record(status, path, old_mode: "100644", new_mode: "100644", old_sha: "a" * 40, new_sha: "b" * 40)
    ":#{old_mode} #{new_mode} #{old_sha} #{new_sha} #{status}\0".b << path.b << "\0".b
  end

  def modified(path, **overrides)
    raw_record("M", path, **overrides)
  end

  def added(path)
    raw_record("A", path, old_mode: "000000", old_sha: ZERO_SHA)
  end

  # Real `git ls-tree -z` bytes.
  def tree_record(path, mode: "100644", type: "blob", sha: "c" * 40)
    "#{mode} #{type} #{sha}\t".b << path.b << "\0".b
  end

  def tree(paths)
    paths.map { |path| tree_record(path) }.join.b
  end

  def records(*raw)
    YoutrackFormula.parse_raw_diff(raw.join.b)
  end

  def base
    YoutrackFormula.parse_base_formulae(tree(SIX_FORMULAE))
  end

  # --- parse_raw_diff ---

  def test_parse_raw_diff_reads_valid_records
    one = modified(FORMULA_YOUTRACK)
    expected_one = { old_mode: "100644", new_mode: "100644", old_sha: "a" * 40, new_sha: "b" * 40, status: "M",
path: FORMULA_YOUTRACK.b }
    assert_equal [expected_one], YoutrackFormula.parse_raw_diff(one)

    many = YoutrackFormula.parse_raw_diff(one + added("README.md") + raw_record("D", "x", new_mode: "000000",
                                                                                          new_sha:  ZERO_SHA))
    assert_equal %w[M A D], many.map { |r| r[:status] }
    assert_equal ["Formula/youtrack-agent-cli.rb", "README.md", "x"], many.map { |r| r[:path] }
    assert_equal %w[000000 100644], [many[1][:old_mode], many[1][:new_mode]]
  end

  def test_parse_raw_diff_of_empty_input_is_an_empty_list
    assert_equal [], YoutrackFormula.parse_raw_diff("")
  end

  def test_parse_raw_diff_keeps_unusual_path_bytes_exact
    {
      "newline in path"             => "Formula/a\nb.rb",
      "space in path"               => "Formula/a b.rb",
      "non-ASCII bytes stay binary" => "Alia\xC5\xBFes/x",
    }.each do |name, path|
      parsed = YoutrackFormula.parse_raw_diff(added(path))
      assert_equal 1, parsed.length, name
      assert_equal path.b, parsed.first[:path], name
      assert_equal Encoding::ASCII_8BIT, parsed.first[:path].encoding, name
    end
  end

  def test_parse_raw_diff_refuses_anything_but_the_strict_grammar
    valid = modified(FORMULA_YOUTRACK)
    {
      "trailing byte"        => "#{valid}x",
      "missing final NUL"    => valid.chop,
      "missing path NUL"     => ":100644 100644 #{"a" * 40} #{"b" * 40} M#{FORMULA_YOUTRACK}\0",
      "rename score"         => raw_record("R100", FORMULA_YOUTRACK),
      "modify score"         => raw_record("M050", FORMULA_YOUTRACK),
      "unknown status"       => raw_record("Z", FORMULA_YOUTRACK),
      "uppercase hex"        => modified(FORMULA_YOUTRACK, old_sha: "A" * 40),
      "39 char sha"          => modified(FORMULA_YOUTRACK, new_sha: "b" * 39),
      "5 digit mode"         => modified(FORMULA_YOUTRACK, old_mode: "10064"),
      "empty path"           => modified(""),
      "junk"                 => "not a diff",
      "second record broken" => "#{valid}junk",
    }.each do |name, bytes|
      error = assert_raises(YoutrackFormula::Error, name) { YoutrackFormula.parse_raw_diff(bytes) }
      assert_includes error.message, "raw diff", name
    end
  end

  def test_parse_raw_diff_refuses_a_non_string
    assert_raises(YoutrackFormula::Error) { YoutrackFormula.parse_raw_diff(nil) }
  end

  # --- parse_base_formulae ---

  def test_parse_base_formulae_keeps_the_regular_formula_files
    assert_equal SIX_FORMULAE.to_set(&:b), YoutrackFormula.parse_base_formulae(tree(SIX_FORMULAE))
  end

  def test_parse_base_formulae_drops_everything_but_regular_depth_one_rb_blobs
    listing = [
      tree_record("Formula/keep.rb"),
      tree_record("Formula/exec.rb", mode: "100755"),
      tree_record("Formula/link.rb", mode: "120000"),
      tree_record("Formula/dir.rb", mode: "040000", type: "tree"),
      tree_record("Formula/sub.rb", mode: "160000", type: "commit"),
      tree_record("Formula/x.txt"),
      tree_record("Formula/y/x.rb"),
    ].join
    assert_equal Set["Formula/keep.rb".b], YoutrackFormula.parse_base_formulae(listing)
  end

  def test_parse_base_formulae_refuses_malformed_listings
    valid = tree_record("Formula/a.rb")
    {
      "space instead of TAB" => "100644 blob #{"c" * 40} Formula/a.rb\0",
      "missing NUL"          => valid.chop,
      "junk"                 => "junk",
      "trailing byte"        => "#{valid}x",
      "uppercase hex"        => tree_record("Formula/a.rb", sha: "C" * 40),
    }.each do |name, bytes|
      error = assert_raises(YoutrackFormula::Error, name) { YoutrackFormula.parse_base_formulae(bytes) }
      assert_includes error.message, "tree listing", name
    end
  end

  # --- gate ---

  def test_gate_classifies_one_modification_of_the_youtrack_formula_as_generated
    assert_equal "generated", YoutrackFormula.gate(records(modified(FORMULA_YOUTRACK)), base)
  end

  def test_gate_classifies_modifications_of_existing_other_formulae_as_unrelated
    one = records(modified("Formula/slack-agent-cli.rb"))
    assert_equal "unrelated", YoutrackFormula.gate(one, base)

    five = records(*OTHER_FORMULAE.map { |path| modified(path) })
    assert_equal 5, five.length
    assert_equal "unrelated", YoutrackFormula.gate(five, base)
  end

  def test_gate_refuses_every_manual_change
    {
      "add of a sharded youtrack formula"                       => [added("Formula/y/youtrack-agent-cli.rb")],
      "add of a capitalised youtrack formula"                   => [added("Formula/Youtrack-agent-cli.rb")],
      "add under a lowercase formula dir"                       => [added("formula/y/youtrack-agent-cli.rb")],
      "add of a long-s alias"                                   => [added("Aliaſes/youtrack-agent-cli")],
      "add of a long-s tap migration map"                       => [added("tap_migrationſ.json")],
      "add of a long-s formula rename map"                      => [added("formula_renameſ.json")],
      "modification of a path not in the base"                  => [modified("Formula/new.rb")],
      "modification of README"                                  => [modified("README.md")],
      "mode change of the youtrack formula"                     => [modified(FORMULA_YOUTRACK, new_mode: "100755")],
      "type change to a symlink"                                => [raw_record("T", FORMULA_YOUTRACK,
                                                                               new_mode: "120000")],
      "deletion of the youtrack formula"                        => [raw_record("D", FORMULA_YOUTRACK,
                                                                               new_mode: "000000",
                                                                               new_sha:  ZERO_SHA)],
      "youtrack plus another formula"                           => [modified(FORMULA_YOUTRACK),
                                                                    modified("Formula/slack-agent-cli.rb")],
      "empty diff"                                              => [],
      "A status with regular modes (status checked on its own)" => [raw_record("A", FORMULA_YOUTRACK)],
      "T status with regular modes (status checked on its own)" => [raw_record("T", "Formula/slack-agent-cli.rb")],
      "case variant of a base path"                             => [modified("Formula/Jira-agent-cli.rb")],
      "unrelated formula with a mode change"                    => [modified("Formula/slack-agent-cli.rb",
                                                                             new_mode: "100755")],
      "unrelated plus an unlisted path"                         => [modified("Formula/slack-agent-cli.rb"),
                                                                    modified("Formula/new.rb")],
    }.each do |name, raw|
      error = assert_raises(YoutrackFormula::Error, name) { YoutrackFormula.gate(records(*raw), base) }
      assert_match(/\Amanual change:/, error.message, name)
    end
  end

  def test_gate_refuses_a_case_variant_even_though_the_lowercase_path_is_in_the_base
    assert_includes base, "Formula/jira-agent-cli.rb".b
    refute_includes base, "Formula/Jira-agent-cli.rb".b
    error = assert_raises(YoutrackFormula::Error) { YoutrackFormula.gate(records(modified("Formula/Jira-agent-cli.rb")), base) }
    assert_match(/\Amanual change:/, error.message)
  end

  def test_gate_lists_at_most_twenty_records_in_the_refusal
    many = records(*Array.new(25) { |i| added("extra#{i}.txt") })
    error = assert_raises(YoutrackFormula::Error) { YoutrackFormula.gate(many, base) }
    assert_includes error.message, "extra19.txt"
    refute_includes error.message, "extra20.txt"
    assert_includes error.message, "... 5 more"
  end

  # --- classify allow_source ---

  def test_classify_without_allow_source_refuses_the_source_fixture
    error = assert_raises(YoutrackFormula::Error) { YoutrackFormula.classify(SOURCE_FIXTURE, TEMPLATE, allow_source: false) }
    assert_includes error.message, "must be the binary formula"
  end

  def test_classify_without_allow_source_still_accepts_the_rendered_binary
    assert_equal "binary", YoutrackFormula.classify(render, TEMPLATE, allow_source: false).fetch("mode")
  end

  # --- main: push ---

  def test_main_push_prints_class_then_source_mode_for_the_fixture
    with_files(SOURCE_FIXTURE) do |formula, template|
      status, out, err = run_main(["push", formula, template])
      assert_equal 0, status
      assert_equal "class=push\nmode=source\n", out
      assert_equal "", err
    end
  end

  def test_main_push_prints_binary_values_for_a_rendered_formula
    with_files(render) do |formula, template|
      status, out, err = run_main(["push", formula, template])
      assert_equal 0, status
      assert_equal <<~OUT, out
        class=push
        mode=binary
        version=0.13.0
        arm64_url=#{url("0.13.0", "arm64")}
        arm64_sha256=#{"a" * 64}
        amd64_url=#{url("0.13.0", "amd64")}
        amd64_sha256=#{"b" * 64}
      OUT
      assert_equal "", err
    end
  end

  def test_main_push_returns_one_for_a_refused_formula
    with_files(render(team: "AAAAAAAAAA")) do |formula, template|
      status, out, err = run_main(["push", formula, template])
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "check-youtrack-formula: formula does not match the template"
    end
  end

  def test_main_push_returns_one_for_a_changed_source_fixture
    with_files("#{SOURCE_FIXTURE}# changed\n") do |formula, template|
      status, out, err = run_main(["push", formula, template])
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "formula does not match the template"
    end
  end

  def test_main_push_returns_one_for_a_missing_formula
    with_files(render) do |_, template, dir|
      status, out, err = run_main(["push", File.join(dir, "missing.rb"), template])
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "check-youtrack-formula: No such file or directory"
    end
  end

  def test_main_push_returns_one_for_a_missing_template
    with_files(render) do |formula, _, dir|
      status, out, err = run_main(["push", formula, File.join(dir, "missing.tmpl")])
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "check-youtrack-formula: No such file or directory"
    end
  end

  def test_main_push_returns_one_for_an_invalid_template
    with_files(render, "no tokens here\n") do |formula, template|
      status, out, err = run_main(["push", formula, template])
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "template does not use the tokens"
    end
  end

  # --- main: pr ---

  def pr_argv(formula, template, dir, diff:, listing: tree(SIX_FORMULAE))
    diff_path = File.join(dir, "diff.raw")
    tree_path = File.join(dir, "lstree.raw")
    File.binwrite(diff_path, diff)
    File.binwrite(tree_path, listing)
    ["pr", diff_path, tree_path, formula, template]
  end

  def test_main_pr_prints_the_generated_class_and_binary_values
    with_files(render) do |formula, template, dir|
      status, out, err = run_main(pr_argv(formula, template, dir, diff: modified(FORMULA_YOUTRACK)))
      assert_equal 0, status
      assert_equal <<~OUT, out
        class=generated
        mode=binary
        version=0.13.0
        arm64_url=#{url("0.13.0", "arm64")}
        arm64_sha256=#{"a" * 64}
        amd64_url=#{url("0.13.0", "amd64")}
        amd64_sha256=#{"b" * 64}
      OUT
      assert_equal "", err
    end
  end

  def test_main_pr_prints_the_unrelated_class_with_source_mode
    with_files(SOURCE_FIXTURE) do |formula, template, dir|
      status, out, err = run_main(pr_argv(formula, template, dir, diff: modified("Formula/slack-agent-cli.rb")))
      assert_equal 0, status
      assert_equal "class=unrelated\nmode=source\n", out
      assert_equal "", err
    end
  end

  def test_main_pr_returns_one_for_a_manual_diff
    with_files(render) do |formula, template, dir|
      status, out, err = run_main(pr_argv(formula, template, dir, diff: added("Formula/y/youtrack-agent-cli.rb")))
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "check-youtrack-formula: manual change:"
    end
  end

  def test_main_pr_refuses_the_source_formula_in_a_generated_diff
    with_files(SOURCE_FIXTURE) do |formula, template, dir|
      status, out, err = run_main(pr_argv(formula, template, dir, diff: modified(FORMULA_YOUTRACK)))
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "must be the binary formula"
    end
  end

  def test_main_pr_returns_one_for_an_unparseable_diff_or_listing
    with_files(render) do |formula, template, dir|
      status, out, err = run_main(pr_argv(formula, template, dir, diff: "junk"))
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "unparseable raw diff"

      status, out, err = run_main(pr_argv(formula, template, dir, diff: modified(FORMULA_YOUTRACK), listing: "junk"))
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "unparseable tree listing"
    end
  end

  def test_main_pr_returns_one_for_a_missing_diff_file
    with_files(render) do |formula, template, dir|
      argv = pr_argv(formula, template, dir, diff: "")
      argv[1] = File.join(dir, "missing.raw")
      status, out, err = run_main(argv)
      assert_equal 1, status
      assert_equal "", out
      assert_includes err, "check-youtrack-formula: No such file or directory"
    end
  end

  # --- main: usage ---

  def test_main_returns_one_with_usage_for_wrong_argument_counts_and_unknown_subcommands
    with_files(render) do |formula, template|
      [
        [],
        ["push"],
        ["push", formula],
        ["push", formula, template, template],
        ["pr"],
        ["pr", formula, template, formula],
        ["pr", formula, template, formula, template, template],
        [formula, template],
        ["bogus", formula, template],
      ].each do |argv|
        status, out, err = run_main(argv)
        assert_equal 1, status, argv.inspect
        assert_equal "", out, argv.inspect
        assert_includes err, "usage: check-youtrack-formula.rb pr DIFF_FILE LSTREE_FILE FORMULA_FILE TEMPLATE_FILE",
                        argv.inspect
        assert_includes err, "check-youtrack-formula.rb push FORMULA_FILE TEMPLATE_FILE", argv.inspect
      end
    end
  end
end
