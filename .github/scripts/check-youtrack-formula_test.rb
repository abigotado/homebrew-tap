#!/usr/bin/env ruby
# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "tmpdir"
require_relative "check-youtrack-formula"

class CheckYoutrackFormulaTest < Minitest::Test
  FORMULA_PATH = File.expand_path("../../Formula/youtrack-agent-cli.rb", __dir__)
  ARM_SHA = "a" * 64
  AMD_SHA = "b" * 64
  RELEASE = "https://github.com/abigotado/agent-clis/releases/download/youtrack-agent-cli"

  # Header and URL/livecheck part of packaging/homebrew/youtrack-agent-cli.rb.tmpl,
  # with the test block abbreviated.
  BINARY_TEMPLATE = <<~'RUBY'
    # frozen_string_literal: true

    # Homebrew Formula for the standard macOS YouTrack CLI: the Developer ID signed
    # binary of a GitHub release. Rendered by .github/scripts/render-tap-formula.rb.
    class YoutrackAgentCli < Formula
      desc "Agent-first JetBrains YouTrack CLI with native macOS Keychain storage"
      homepage "https://github.com/abigotado/agent-clis/tree/main/youtrack-agent-cli"
      version "@@VERSION@@"
      license "MIT"

      depends_on macos: :ventura

      on_macos do
        on_arm do
          url "@@ARM64_URL@@"
          sha256 "@@ARM64_SHA256@@"
        end

        on_intel do
          url "@@AMD64_URL@@"
          sha256 "@@AMD64_SHA256@@"
        end

        livecheck do
          url "https://github.com/abigotado/agent-clis.git"
          regex(%r{^youtrack-agent-cli/v?(\d+(?:\.\d+)+)$}i)
        end
      end

      def install
        bin.install "youtrack-agent-cli"
      end

      test do
        signed = "#{bin}/youtrack-agent-cli"
        details = shell_output("/usr/bin/codesign -dvv #{signed} 2>&1").lines.map(&:chomp)
        assert_includes details, "Identifier=@@IDENTIFIER@@"
        system "/usr/bin/codesign", "--verify", "--strict", signed
      end
    end
  RUBY

  def release_url(version, arch, file_version = version)
    "#{RELEASE}/v#{version}/youtrack-agent-cli_#{file_version}_darwin_#{arch}.tar.gz"
  end

  def binary(arm_url: release_url("0.13.0", "arm64"), amd_url: release_url("0.13.0", "amd64"))
    BINARY_TEMPLATE
      .sub("@@VERSION@@", "0.13.0")
      .sub("@@ARM64_URL@@", arm_url)
      .sub("@@ARM64_SHA256@@", ARM_SHA)
      .sub("@@AMD64_URL@@", amd_url)
      .sub("@@AMD64_SHA256@@", AMD_SHA)
      .sub("@@IDENTIFIER@@", "dev.abigotado.youtrack-agent-cli")
  end

  def source
    File.read(FORMULA_PATH)
  end

  def assert_refused(text, message)
    error = assert_raises(YoutrackFormula::Error) { YoutrackFormula.classify(text) }
    assert_includes error.message, message
  end

  def test_real_formula_classifies_as_source
    assert_equal "source", YoutrackFormula.classify(source)
  end

  def test_filled_template_classifies_as_binary
    assert_equal "binary", YoutrackFormula.classify(binary)
  end

  def test_http_url_is_refused
    assert_refused(source.sub("https://github.com/abigotado/agent-clis\"", "http://github.com/abigotado/agent-clis\""),
                   "non-https URL: http://github.com/abigotado/agent-clis")
  end

  def test_binary_with_foreign_homepage_is_refused
    text = binary.sub("https://github.com/abigotado/agent-clis/tree/main/youtrack-agent-cli", "https://example.org/home")
    assert_refused(text, "unexpected URL in binary formula: https://example.org/home")
  end

  def test_binary_with_other_cli_release_url_is_refused
    other = "https://github.com/abigotado/agent-clis/releases/download/confluence-cli/v1.0.0/confluence-cli_1.0.0_darwin_arm64.tar.gz"
    assert_refused(binary.sub("  def install", "  # #{other}\n  def install"),
                   "unexpected URL in binary formula: #{other}")
  end

  def test_binary_with_one_release_url_is_refused
    text = binary.sub(/^\s*on_intel do.*?^\s*end\n/m, "")
    assert_refused(text, "binary formula needs exactly two release URLs, found 1")
  end

  def test_binary_with_two_arm64_urls_is_refused
    text = binary(amd_url: release_url("0.13.0", "arm64"))
    assert_refused(text, "release URLs must be one arm64 and one amd64")
  end

  def test_binary_with_different_versions_between_arches_is_refused
    text = binary(amd_url: release_url("0.13.1", "amd64"))
    assert_refused(text, "release URLs have different versions")
  end

  def test_release_url_with_file_version_differing_from_tag_is_refused
    bad = release_url("0.13.0", "amd64", "0.13.1")
    assert_refused(binary(amd_url: bad), "unexpected URL in binary formula: #{bad}")
  end

  def test_binary_with_resource_block_is_refused
    text = binary.sub("  def install", "  resource \"x\" do\n  end\n\n  def install")
    assert_refused(text, "binary formula must not contain a resource block")
  end

  def test_binary_depending_on_go_is_refused
    text = binary.sub("  depends_on macos: :ventura", "  depends_on macos: :ventura\n  depends_on \"go\" => :build")
    assert_refused(text, 'binary formula must not depend on "go"')
  end

  def test_binary_without_livecheck_url_is_refused
    text = binary.sub("url \"https://github.com/abigotado/agent-clis.git\"", "url :stable")
    assert_refused(text, "binary formula needs exactly one livecheck URL")
  end

  def test_mixed_release_and_source_archive_urls_are_refused
    archive = "https://github.com/abigotado/agent-clis/archive/refs/tags/youtrack-agent-cli/v0.13.0.tar.gz"
    assert_refused(binary.sub("  def install", "  # #{archive}\n  def install"),
                   "mixed source and binary URLs")
  end

  def test_source_with_two_archive_urls_is_refused
    archive = "https://github.com/abigotado/agent-clis/archive/refs/tags/youtrack-agent-cli/v0.12.0.tar.gz"
    text = source.sub("  license", "  url \"#{archive}\"\n  license")
    assert_refused(text, "source formula needs exactly one archive URL, found 2")
  end

  def test_source_with_malformed_archive_suffix_is_refused
    text = source.sub("v0.12.0.tar.gz", "v0.12.0-rc1.tar.gz")
    assert_refused(text, "malformed source archive URL: ")
  end

  def test_source_with_non_proxy_resource_url_is_refused
    text = source.sub("https://proxy.golang.org/github.com/creack/pty/@v/v1.1.24.zip", "https://example.com/x.zip")
    assert_refused(text, "unexpected URL in source formula: https://example.com/x.zip")
  end

  def test_text_without_urls_is_refused
    assert_refused("class Foo < Formula\nend\n", "no youtrack-agent-cli release or source archive URL found")
  end

  def test_release_url_on_lookalike_host_is_refused
    bad = release_url("0.13.0", "amd64").sub("github.com/", "github.com.evil.example/")
    assert_refused(binary(amd_url: bad), "unexpected URL in binary formula: #{bad}")
  end

  def test_release_url_of_another_owner_is_refused
    bad = release_url("0.13.0", "amd64").sub("abigotado", "mallory")
    assert_refused(binary(amd_url: bad), "unexpected URL in binary formula: #{bad}")
  end

  def test_only_lookalike_release_urls_are_refused
    arm = release_url("0.13.0", "arm64").sub("github.com/", "github.com.evil.example/")
    amd = release_url("0.13.0", "amd64").sub("github.com/", "github.com.evil.example/")
    assert_refused(binary(arm_url: arm, amd_url: amd), "no youtrack-agent-cli release or source archive URL found")
  end

  def test_main_prints_mode_and_returns_zero_for_real_formula
    out = StringIO.new
    status = nil
    _, err = capture_io { status = YoutrackFormula.main([FORMULA_PATH], out: out) }
    assert_equal 0, status
    assert_equal "mode=source\n", out.string
    assert_equal "", err
  end

  def test_main_returns_one_for_missing_path
    Dir.mktmpdir do |dir|
      out = StringIO.new
      status = nil
      _, err = capture_io { status = YoutrackFormula.main([File.join(dir, "missing.rb")], out: out) }
      assert_equal 1, status
      assert_equal "", out.string
      assert_includes err, "check-youtrack-formula: No such file or directory"
    end
  end

  def test_main_returns_one_for_refused_formula
    Dir.mktmpdir do |dir|
      path = File.join(dir, "f.rb")
      File.write(path, "no urls here\n")
      out = StringIO.new
      status = nil
      _, err = capture_io { status = YoutrackFormula.main([path], out: out) }
      assert_equal 1, status
      assert_equal "", out.string
      assert_includes err, "no youtrack-agent-cli release or source archive URL found"
    end
  end

  def test_main_returns_one_for_wrong_argument_count
    [[], %w[a b]].each do |argv|
      out = StringIO.new
      status = nil
      _, err = capture_io { status = YoutrackFormula.main(argv, out: out) }
      assert_equal 1, status, "argv=#{argv.inspect}"
      assert_equal "", out.string
      assert_includes err, "usage: check-youtrack-formula.rb FORMULA_PATH"
    end
  end
end
