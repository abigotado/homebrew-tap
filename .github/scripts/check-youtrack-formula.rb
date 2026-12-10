#!/usr/bin/env ruby
# frozen_string_literal: true

# Classifies Formula/youtrack-agent-cli.rb and fails closed on anything else.
#
# source: the pinned, temporary exemption for the current source-build formula.
#   The text must hash to SOURCE_FORMULA_SHA256. The PR that switches the formula
#   to the signed binary removes this branch.
# binary: the formula must match the template exactly, byte for byte, with only
#   the template's @@TOKEN@@ values varying and each constrained to the pattern
#   its renderer (agent-clis .github/scripts/render-tap-formula.rb) validates.
#   The binary formula is produced by that renderer, so anything else is refused.
#
# The template copy in .github/templates/ must be updated together with the
# agent-clis template, and SIGNING_* below with tools/sign-release/config.json.
#
# The printed values are regex-constrained, so they are safe to append to
# GITHUB_OUTPUT.
require "digest"

module YoutrackFormula
  class Error < StandardError; end

  # Temporary exemption: SHA-256 of the exact bytes of the current source-build
  # formula. The PR that switches the formula to the signed binary removes it.
  SOURCE_FORMULA_SHA256 = "b946d2872845a434aa51ffe4a14bda7972353366cef14da8b53d32bec7be227e"

  URL_PREFIX = "https://github.com/abigotado/agent-clis/releases/download/"
  TAG_PREFIX = "youtrack-agent-cli/v"
  TIME_FORMAT = "%Y-%m-%dT%H:%M:%SZ"
  TOKEN = /@@([A-Z0-9_]+)@@/.freeze
  OUTPUT_KEYS = %w[version arm64_url arm64_sha256 amd64_url amd64_sha256].freeze

  # The tokens the renderer knows; a template must use exactly these.
  TOKENS = %w[
    AMD64_SHA256 AMD64_URL ARM64_SHA256 ARM64_URL CERT_SHA1 COMMIT COMMIT_TIME
    IDENTIFIER TEAM VERSION
  ].freeze

  # Same values as agent-clis tools/sign-release/config.json (cert_sha1 lowercase,
  # as the renderer downcases it).
  FIXED = {
    "IDENTIFIER" => "dev.abigotado.youtrack-agent-cli",
    "TEAM" => "5XCS9FFW5Z",
    "CERT_SHA1" => "7b35c31607418a25a53010e73cb997c119f0a853",
  }.freeze

  # The same patterns as the renderer, unanchored; the whole formula is anchored.
  PATTERNS = {
    "VERSION" => '(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)',
    "COMMIT" => "[0-9a-f]{40}",
    "COMMIT_TIME" => "[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z",
    "AMD64_SHA256" => "[0-9a-f]{64}",
    "ARM64_SHA256" => "[0-9a-f]{64}",
    "AMD64_URL" => 'https://github\.com/abigotado/agent-clis/releases/download/[A-Za-z0-9._~%/-]+',
    "ARM64_URL" => 'https://github\.com/abigotado/agent-clis/releases/download/[A-Za-z0-9._~%/-]+',
  }.freeze

  module_function

  def classify(text, template)
    raise Error, "formula must be a string" unless text.is_a?(String) && template.is_a?(String)

    text = text.b
    return { "mode" => "source" } if Digest::SHA256.hexdigest(text) == SOURCE_FORMULA_SHA256

    match = matcher(template.b).match(text)
    raise Error, "formula does not match the template" unless match

    values = OUTPUT_KEYS.to_h { |key| [key, match[key]] }
    raise Error, "commit time is not a valid UTC time: #{match['commit_time'].inspect}" unless valid_time?(match["commit_time"])

    version = values["version"]
    %w[arm64 amd64].each { |arch| check_url(values["#{arch}_url"], version, arch) }
    { "mode" => "binary" }.merge(values)
  end

  # Builds \A...\z from the template. Literal parts are escaped, the first use of
  # a token is a named group and later uses must repeat it.
  def matcher(template)
    parts = template.split(TOKEN, -1)
    used = parts.each_slice(2).filter_map { |_, token| token }
    unknown = used.uniq - TOKENS
    raise Error, "template uses unknown tokens: #{unknown.join(', ')}" unless unknown.empty?

    missing = TOKENS - used
    raise Error, "template does not use the tokens: #{missing.join(', ')}" unless missing.empty?

    seen = {}
    source = parts.each_with_index.map do |part, index|
      if index.even?
        raise Error, "template holds a stray @@" if part.include?("@@")

        next Regexp.escape(part)
      end

      next Regexp.escape(FIXED.fetch(part)) if FIXED.key?(part)
      next "\\k<#{part.downcase}>" if seen[part]

      seen[part] = true
      "(?<#{part.downcase}>#{PATTERNS.fetch(part)})"
    end.join
    begin
      Regexp.new("\\A#{source}\\z")
    rescue RegexpError => e
      raise Error, "template does not compile to a matcher: #{e.message}"
    end
  end

  def valid_time?(text)
    Time.utc(text[0, 4].to_i, text[5, 2].to_i, text[8, 2].to_i, text[11, 2].to_i, text[14, 2].to_i, text[17, 2].to_i)
        .strftime(TIME_FORMAT) == text
  rescue ArgumentError
    false
  end

  # The renderer's check_url: the release of this version and the archive name
  # from config.json darwin_archives; only the tag's slash may be %2F.
  def check_url(url, version, arch)
    asset = "youtrack-agent-cli_#{version}_darwin_#{arch}.tar.gz"
    tag = "#{TAG_PREFIX}#{version}"
    allowed = [tag, tag.sub("/", "%2F")].map { |segment| "#{URL_PREFIX}#{segment}/#{asset}" }
    return if allowed.include?(url)

    raise Error, "#{arch} url must be #{allowed.join(' or ')}, got #{url.inspect}"
  end

  def main(argv, out: $stdout)
    unless argv.length == 2
      warn "usage: check-youtrack-formula.rb FORMULA_PATH TEMPLATE_PATH"
      return 1
    end
    result = classify(File.binread(argv[0]), File.binread(argv[1]))
    lines = result.map do |key, value|
      raise Error, "unsafe output value for #{key}" if value.match?(/[\n\r=]/)

      "#{key}=#{value}"
    end
    out.puts lines
    0
  rescue Error, SystemCallError => e
    warn "check-youtrack-formula: #{e.message}"
    1
  end
end

exit(YoutrackFormula.main(ARGV)) if $PROGRAM_NAME == __FILE__
