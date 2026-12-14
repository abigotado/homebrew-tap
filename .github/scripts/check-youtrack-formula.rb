#!/usr/bin/env ruby
# frozen_string_literal: true

# Judges a pull request that touches the youtrack-agent-cli formula, default deny.
#
# gate: the diff against the base commit must be exactly one of two shapes. Any
#   other diff is a manual change and fails, whatever it contains.
#   generated: one modification of Formula/youtrack-agent-cli.rb.
#   unrelated: modifications of other formulae that already exist in the base tree.
#   Paths are compared byte for byte, never by shape. An added, renamed or retyped
#   path is never a modification, so Homebrew's resolver routes and APFS name
#   folding need no modelling here.
#
# classify then judges the content of Formula/youtrack-agent-cli.rb.
# source: the pinned, temporary exemption for the current source-build formula.
#   The text must hash to SOURCE_FORMULA_SHA256. The PR that switches the formula
#   to the signed binary removes this branch. A generated PR may not use it.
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

# Gates youtrack-agent-cli formula pull requests and classifies the formula.
module YoutrackFormula
  class Error < StandardError; end

  # Temporary exemption: SHA-256 of the exact bytes of the current source-build
  # formula. The PR that switches the formula to the signed binary removes it.
  SOURCE_FORMULA_SHA256 = "b946d2872845a434aa51ffe4a14bda7972353366cef14da8b53d32bec7be227e"

  URL_PREFIX = "https://github.com/abigotado/agent-clis/releases/download/"
  TAG_PREFIX = "youtrack-agent-cli/v"
  TIME_FORMAT = "%Y-%m-%dT%H:%M:%SZ"
  TOKEN = /@@([A-Z0-9_]+)@@/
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
    "TEAM"       => "5XCS9FFW5Z",
    "CERT_SHA1"  => "7b35c31607418a25a53010e73cb997c119f0a853",
  }.freeze

  # The same patterns as the renderer, unanchored; the whole formula is anchored.
  PATTERNS = {
    "VERSION"      => '(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)',
    "COMMIT"       => "[0-9a-f]{40}",
    "COMMIT_TIME"  => "[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z",
    "AMD64_SHA256" => "[0-9a-f]{64}",
    "ARM64_SHA256" => "[0-9a-f]{64}",
    "AMD64_URL"    => 'https://github\.com/abigotado/agent-clis/releases/download/[A-Za-z0-9._~%/-]+',
    "ARM64_URL"    => 'https://github\.com/abigotado/agent-clis/releases/download/[A-Za-z0-9._~%/-]+',
  }.freeze

  YOUTRACK_PATH = "Formula/youtrack-agent-cli.rb".b.freeze
  REGULAR_MODE = "100644"
  RAW_RECORD = /\G:([0-7]{6}) ([0-7]{6}) ([0-9a-f]{40}) ([0-9a-f]{40}) ([ADMTUX])\x00([^\x00]+)\x00/n
  TREE_RECORD = /\G([0-7]{6}) (blob|tree|commit) ([0-9a-f]{40})\t([^\x00]+)\x00/n
  FORMULA_PATH = %r{\AFormula/[^/]+\.rb\z}n
  LISTED_RECORDS = 20

  module_function

  # Strict parser of `git diff --raw -z --no-renames --no-abbrev` output.
  def parse_raw_diff(bytes)
    raise Error, "raw diff must be a string" unless bytes.is_a?(String)

    bytes = bytes.b
    records = []
    pos = 0
    while pos < bytes.bytesize
      match = RAW_RECORD.match(bytes, pos)
      raise Error, "unparseable raw diff at byte #{pos}" if match.nil? || match.begin(0) != pos

      records << {
        old_mode: match[1], new_mode: match[2], old_sha: match[3], new_sha: match[4],
        status: match[5], path: match[6]
      }
      pos = match.end(0)
    end
    records
  end

  # Strict parser of `git ls-tree -z BASE Formula/` output; returns the paths of
  # the regular depth-1 Formula/*.rb files.
  def parse_base_formulae(bytes)
    raise Error, "tree listing must be a string" unless bytes.is_a?(String)

    bytes = bytes.b
    paths = Set.new
    pos = 0
    while pos < bytes.bytesize
      match = TREE_RECORD.match(bytes, pos)
      raise Error, "unparseable tree listing at byte #{pos}" if match.nil? || match.begin(0) != pos

      mode, type, _sha, path = match.captures
      paths << path if mode == REGULAR_MODE && type == "blob" && FORMULA_PATH.match?(path)
      pos = match.end(0)
    end
    paths
  end

  # Returns "generated" or "unrelated"; anything else is a manual change.
  def gate(records, base_formulae)
    base = Set.new(base_formulae.map(&:b))
    modified = records.all? do |r|
      r[:status] == "M" && r[:old_mode] == REGULAR_MODE && r[:new_mode] == REGULAR_MODE
    end
    paths = records.map { |r| r[:path].b }
    return "generated" if modified && paths == [YOUTRACK_PATH]

    known = paths.all? { |path| base.include?(path) }
    return "unrelated" if modified && !paths.empty? && paths.none?(YOUTRACK_PATH) && known

    listed = records.first(LISTED_RECORDS).map do |r|
      shown_path = r[:path].b.inspect
      "#{r[:status]} #{r[:old_mode]}>#{r[:new_mode]} #{shown_path}"
    end
    more = records.length - LISTED_RECORDS
    listed << "... #{more} more" if more.positive?
    diff = listed.empty? ? "empty" : listed.join("; ")
    raise Error, "manual change: the operator reviews this PR by hand; diff: #{diff}"
  end

  def classify(text, template, allow_source: true)
    raise Error, "formula must be a string" if !text.is_a?(String) || !template.is_a?(String)

    text = text.b
    if Digest::SHA256.hexdigest(text) == SOURCE_FORMULA_SHA256
      raise Error, "a generated change must be the binary formula, not the pinned source formula" unless allow_source

      return { "mode" => "source" }
    end

    match = matcher(template.b).match(text)
    raise Error, "formula does not match the template" unless match

    values = OUTPUT_KEYS.to_h { |key| [key, match[key]] }
    unless valid_time?(match["commit_time"])
      raise Error,
            "commit time is not a valid UTC time: #{match["commit_time"].inspect}"
    end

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
    raise Error, "template uses unknown tokens: #{unknown.join(", ")}" unless unknown.empty?

    missing = TOKENS - used
    raise Error, "template does not use the tokens: #{missing.join(", ")}" unless missing.empty?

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

    raise Error, "#{arch} url must be #{allowed.join(" or ")}, got #{url.inspect}"
  end

  def main(argv, out: $stdout)
    result =
      case argv.first
      when "pr"
        return usage if argv.length != 5

        records = parse_raw_diff(File.binread(argv[1]))
        cls = gate(records, parse_base_formulae(File.binread(argv[2])))
        { "class" => cls }.merge(classify(File.binread(argv[3]), File.binread(argv[4]),
                                          allow_source: cls == "unrelated"))
      when "push"
        return usage if argv.length != 3

        { "class" => "push" }.merge(classify(File.binread(argv[1]), File.binread(argv[2]), allow_source: true))
      else
        return usage
      end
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

  def usage
    warn "usage: check-youtrack-formula.rb pr DIFF_FILE LSTREE_FILE FORMULA_FILE TEMPLATE_FILE\n       " \
         "check-youtrack-formula.rb push FORMULA_FILE TEMPLATE_FILE"
    1
  end
end

exit(YoutrackFormula.main(ARGV)) if $PROGRAM_NAME == __FILE__
