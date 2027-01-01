#!/usr/bin/env ruby
# Checks this repository's files offline, with only Ruby's standard library (no installs, no network):
#   1. every YAML file parses;
#   2. issue forms (.github/ISSUE_TEMPLATE/*.yml) have the shape GitHub needs to show them;
#      and no "Qn YYYY" option in an issue form is a quarter already past (today is CHECK_REPO_TODAY=YYYY-MM-DD when
#      set, else the current UTC date), so the Target quarter list is noticed when it goes stale each quarter;
#      and every issue form carries the same "**Keep it safe to post.**" note (if any form has one, all must, word
#      for word), so the security-reporting wording in the forms cannot drift apart;
#   3. the issue chooser config (.github/ISSUE_TEMPLATE/config.yml) is well formed;
#   4. Markdown issue templates (.github/ISSUE_TEMPLATE/*.md) have front matter with name and about, a known issue
#      type and a list of labels;
#   5. no dropdown offers a quarter ("Qn YYYY") that has already ended (UTC), so a hand-edited list cannot go stale;
#   6. the organisation profile (profile/README.md) exists, and every local file a Markdown file
#      links to (links, images, HTML src/href) exists.
# Run from anywhere: ruby scripts/check-repo.rb [root]. The root defaults to this repository; the self-test
# (scripts/check-repo-test.rb) passes fixture folders. Exits 1 and lists each problem when anything is wrong.
require "date"
require "yaml"

# ci-local runs this in a cleared environment (no LANG), where Ruby would read files as US-ASCII and stop on the
# first non-ASCII character. The repo's files are UTF-8.
Encoding.default_external = Encoding::UTF_8

ROOT = File.expand_path(ARGV[0] || File.join(__dir__, ".."))
Dir.chdir(ROOT)
problems = []
checked = 0
md_count = 0

yaml_files = Dir.glob("**/*.{yml,yaml}", File::FNM_DOTMATCH).reject { |f| f.start_with?(".git/") }.sort
docs = {}
yaml_files.each do |f|
  checked += 1
  begin
    docs[f] = YAML.safe_load(File.read(f, encoding: "UTF-8"))
  rescue Psych::Exception => e
    problems << "#{f}: YAML does not parse: #{e.message}"
  end
end

TODAY = ENV["CHECK_REPO_TODAY"].to_s.empty? ? Time.now.utc.to_date : Date.iso8601(ENV["CHECK_REPO_TODAY"])
CURRENT_QUARTER = TODAY.year * 4 + (TODAY.month - 1) / 3
quarter_label = "Q#{CURRENT_QUARTER % 4 + 1} #{CURRENT_QUARTER / 4}"

FIELD_TYPES = %w[markdown textarea input dropdown checkboxes].freeze
QUARTER = /\AQ([1-4]) (\d{4})\z/
str = ->(v) { v.is_a?(String) && !v.strip.empty? }
SAFETY_NOTE = /^\*\*Keep it safe to post\.\*\*.*$/
safety_notes = {}

Dir.glob(".github/ISSUE_TEMPLATE/*.{yml,yaml}").sort.each do |f|
  next if File.basename(f, ".*") == "config"
  next unless docs.key?(f)
  form = docs[f]
  checked += 1
  unless form.is_a?(Hash)
    problems << "#{f}: issue form must be a mapping"
    next
  end
  %w[name description].each { |k| problems << "#{f}: '#{k}' must be a non-empty string" unless str.(form[k]) }
  body = form["body"]
  unless body.is_a?(Array) && !body.empty?
    problems << "#{f}: 'body' must be a non-empty list"
    next
  end
  ids = []
  body.each_with_index do |item, i|
    at = "#{f}: body[#{i}]"
    unless item.is_a?(Hash) && FIELD_TYPES.include?(item["type"])
      problems << "#{at}: 'type' must be one of #{FIELD_TYPES.join(', ')}"
      next
    end
    attrs = item["attributes"]
    unless attrs.is_a?(Hash)
      problems << "#{at}: 'attributes' must be a mapping"
      next
    end
    if item["type"] == "markdown"
      problems << "#{at}: markdown needs 'attributes.value'" unless str.(attrs["value"])
      note = attrs["value"].to_s[SAFETY_NOTE]
      safety_notes[f] ||= note.strip if note
      next
    end
    problems << "#{at}: #{item['type']} needs 'attributes.label'" unless str.(attrs["label"])
    if item.key?("id")
      id = item["id"].to_s
      problems << "#{at}: id '#{id}' may only use letters, digits, - and _" unless id.match?(/\A[A-Za-z0-9_-]+\z/)
      problems << "#{at}: id '#{id}' is used twice" if ids.include?(id)
      ids << id
    end
    opts = attrs["options"]
    Array(opts).each do |o|
      label = o.is_a?(Hash) ? o["label"] : o
      next unless label.is_a?(String) && (m = label.strip.match(/\AQ([1-4]) (\d{4})\z/))
      next unless m[2].to_i * 4 + m[1].to_i - 1 < CURRENT_QUARTER
      problems << "#{at}: option '#{label.strip}' is a past quarter (the current quarter is #{quarter_label}); drop it"
    end
    case item["type"]
    when "dropdown"
      problems << "#{at}: dropdown needs a non-empty 'attributes.options' list" unless opts.is_a?(Array) && !opts.empty?
      Array(opts).each do |o|
        m = o.to_s.strip.match(QUARTER)
        next unless m && m[2].to_i * 4 + m[1].to_i - 1 < CURRENT_QUARTER
        problems << "#{at}: option '#{o}' is a quarter that has ended; remove it and add the next one"
      end
    when "checkboxes"
      unless opts.is_a?(Array) && !opts.empty? && opts.all? { |o| o.is_a?(Hash) && str.(o["label"]) }
        problems << "#{at}: checkboxes need 'attributes.options', each with a 'label'"
      end
    end
  end
end

# The forms' "Keep it safe to post." notes tell people how to report a security problem; they must match exactly.
unless safety_notes.empty?
  forms = Dir.glob(".github/ISSUE_TEMPLATE/*.{yml,yaml}").sort.reject { |f| File.basename(f, ".*") == "config" }
  forms.select { |f| docs[f].is_a?(Hash) }.each do |f|
    problems << "#{f}: has no '**Keep it safe to post.**' note, which the other issue forms have" unless safety_notes[f]
  end
  if safety_notes.values.uniq.size > 1
    reference = safety_notes.values.group_by(&:itself).max_by { |_, v| v.size }.first
    safety_notes.each do |f, note|
      next if note == reference
      problems << "#{f}: the '**Keep it safe to post.**' note differs from the other issue forms'; use exactly: #{reference}"
    end
  end
end

Dir.glob(".github/ISSUE_TEMPLATE/config.{yml,yaml}").each do |f|
  next unless docs.key?(f)
  cfg = docs[f]
  checked += 1
  unless cfg.is_a?(Hash)
    problems << "#{f}: must be a mapping"
    next
  end
  if cfg.key?("blank_issues_enabled") && ![true, false].include?(cfg["blank_issues_enabled"])
    problems << "#{f}: 'blank_issues_enabled' must be true or false"
  end
  Array(cfg["contact_links"]).each_with_index do |link, i|
    at = "#{f}: contact_links[#{i}]"
    unless link.is_a?(Hash)
      problems << "#{at}: must be a mapping"
      next
    end
    %w[name url about].each { |k| problems << "#{at}: '#{k}' must be a non-empty string" unless str.(link[k]) }
    problems << "#{at}: url must start with https://" if str.(link["url"]) && !link["url"].start_with?("https://")
  end
end

# Markdown issue templates: GitHub reads the --- front matter and silently leaves a template out of the chooser when
# it is broken, so check it here. Issue types are the organisation's (Settings > Planning > Issue types, 28 Dec 2026).
ISSUE_TYPES = %w[Task Bug Feature Epic Initiative].freeze
Dir.glob(".github/ISSUE_TEMPLATE/*.md").sort.each do |f|
  checked += 1
  m = File.read(f, encoding: "UTF-8").match(/\A---\r?\n(.*?)^---\s*$/m)
  unless m
    problems << "#{f}: must start with a --- front matter block"
    next
  end
  begin
    fm = YAML.safe_load(m[1])
  rescue Psych::Exception => e
    problems << "#{f}: front matter YAML does not parse: #{e.message}"
    next
  end
  unless fm.is_a?(Hash)
    problems << "#{f}: front matter must be a mapping"
    next
  end
  %w[name about].each { |k| problems << "#{f}: '#{k}' must be a non-empty string" unless str.(fm[k]) }
  if fm.key?("type") && !ISSUE_TYPES.include?(fm["type"])
    problems << "#{f}: type '#{fm['type']}' is not one of the organisation's issue types (#{ISSUE_TYPES.join(', ')})"
  end
  if fm.key?("labels") && !(fm["labels"].is_a?(Array) && fm["labels"].all? { |l| str.(l) })
    problems << "#{f}: 'labels' must be a list of strings"
  end
end

problems << "profile/README.md is missing (GitHub shows it on the organisation page)" unless File.file?("profile/README.md")

Dir.glob("**/*.md", File::FNM_DOTMATCH).reject { |f| f.start_with?(".git/") }.sort.each do |f|
  checked += 1
  md_count += 1
  text = File.read(f, encoding: "UTF-8").gsub(/```.*?```/m, "")
  targets = text.scan(/!?\[[^\]]*\]\(\s*<?([^)\s>]+)/).flatten + text.scan(/\b(?:src|href)\s*=\s*["']([^"']+)["']/i).flatten
  targets.each do |t|
    next if t.match?(%r{\A(?:[a-z][a-z0-9+.-]*:|//|#)}i)
    path = t.sub(/[?#].*\z/, "")
    next if path.empty?
    full = path.start_with?("/") ? File.join(ROOT, path) : File.join(File.dirname(f), path)
    problems << "#{f}: links to '#{t}', which does not exist" unless File.exist?(full)
  end
end

if problems.empty?
  puts "check-repo: #{checked} checks pass, 0 fail (#{yaml_files.size} YAML files, #{md_count} Markdown files)"
else
  puts problems
  puts "check-repo: #{problems.size} problem(s) found"
  exit 1
end
