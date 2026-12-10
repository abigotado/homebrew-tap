#!/usr/bin/env ruby
# frozen_string_literal: true

# Classifies Formula/youtrack-agent-cli.rb as the legacy source build or the
# Developer ID signed binary formula, and fails closed on anything else.
module YoutrackFormula
  class Error < StandardError; end

  BASE = "https://github.com/abigotado/agent-clis"
  SOURCE_HOMEPAGE = BASE
  BINARY_HOMEPAGE = "#{BASE}/tree/main/youtrack-agent-cli"
  LIVECHECK_URL = "#{BASE}.git"
  ARCHIVE_PREFIX = "#{BASE}/archive/refs/tags/youtrack-agent-cli/v"
  ARCHIVE_SUFFIX = /\A\d+\.\d+\.\d+\.tar\.gz\z/
  RELEASE_URL = %r{\Ahttps://github\.com/abigotado/agent-clis/releases/download/youtrack-agent-cli/v(\d+\.\d+\.\d+)/youtrack-agent-cli_\1_darwin_(arm64|amd64)\.tar\.gz\z}
  GOPROXY_URL = %r{\Ahttps://proxy\.golang\.org/[^\s"]+\.zip\z}
  URL_PATTERN = %r{https?://[^\s"']*}

  module_function

  def classify(text)
    urls = text.scan(URL_PATTERN)
    insecure = urls.reject { |url| url.start_with?("https://") }
    raise Error, "non-https URL: #{insecure.first}" unless insecure.empty?

    releases = urls.select { |url| RELEASE_URL.match?(url) }
    archives = urls.select { |url| url.start_with?(ARCHIVE_PREFIX) }
    raise Error, "mixed source and binary URLs" if !releases.empty? && !archives.empty?
    return classify_binary(text, urls, releases) unless releases.empty?
    return classify_source(urls, archives) unless archives.empty?

    raise Error, "no youtrack-agent-cli release or source archive URL found"
  end

  def classify_binary(text, urls, releases)
    other = urls - releases
    unknown = other.reject { |url| [BINARY_HOMEPAGE, LIVECHECK_URL].include?(url) }
    raise Error, "unexpected URL in binary formula: #{unknown.first}" unless unknown.empty?
    raise Error, "binary formula needs exactly one homepage URL" unless other.count(BINARY_HOMEPAGE) == 1
    raise Error, "binary formula needs exactly one livecheck URL" unless other.count(LIVECHECK_URL) == 1
    raise Error, "binary formula needs exactly two release URLs, found #{releases.length}" unless releases.length == 2

    parsed = releases.map { |url| RELEASE_URL.match(url) }
    raise Error, "release URLs must be one arm64 and one amd64" unless parsed.map { |m| m[2] }.sort == %w[amd64 arm64]
    raise Error, "release URLs have different versions" unless parsed.map { |m| m[1] }.uniq.length == 1
    raise Error, "binary formula must not contain a resource block" if text.match?(/^\s*resource\s/)
    raise Error, 'binary formula must not depend on "go"' if text.match?(/depends_on\s*\(?\s*"go"/)

    "binary"
  end

  def classify_source(urls, archives)
    raise Error, "source formula needs exactly one archive URL, found #{archives.length}" unless archives.length == 1
    unless ARCHIVE_SUFFIX.match?(archives.first.delete_prefix(ARCHIVE_PREFIX))
      raise Error, "malformed source archive URL: #{archives.first}"
    end

    rest = urls - archives
    unknown = rest.reject { |url| url == SOURCE_HOMEPAGE || GOPROXY_URL.match?(url) }
    raise Error, "unexpected URL in source formula: #{unknown.first}" unless unknown.empty?
    raise Error, "source formula needs exactly one homepage URL" unless rest.count(SOURCE_HOMEPAGE) == 1

    "source"
  end

  def main(argv, out: $stdout)
    unless argv.length == 1
      warn "usage: check-youtrack-formula.rb FORMULA_PATH"
      return 1
    end
    out.puts "mode=#{classify(File.read(argv.first))}"
    0
  rescue Error, SystemCallError => e
    warn "check-youtrack-formula: #{e.message}"
    1
  end
end

exit(YoutrackFormula.main(ARGV)) if $PROGRAM_NAME == __FILE__
