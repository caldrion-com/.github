#!/usr/bin/env ruby
# Self-test for scripts/check-repo.rb, standard library only: runs the checker on small fixture folders built in a
# temporary directory. A clean folder must pass (exit 0); each broken one must fail (exit 1) with its own message, so
# a rule that stops firing is noticed. Run: ruby scripts/check-repo-test.rb
require "fileutils"
require "open3"
require "tmpdir"

Encoding.default_external = Encoding::UTF_8
CHECKER = File.expand_path("check-repo.rb", __dir__)

FORM = <<~YAML
  name: Bug
  description: Something is broken
  body:
    - type: markdown
      attributes:
        value: Thanks for the report.
    - type: textarea
      id: what
      attributes:
        label: What happened
YAML
CONFIG = <<~YAML
  blank_issues_enabled: false
  contact_links:
    - name: Help
      url: https://example.com/help
      about: Where to ask
YAML
TASK = <<~MD
  ---
  name: Task
  about: A piece of work
  type: Task
  labels: [task]
  ---

  What needs doing.
MD
CLEAN = {
  ".github/ISSUE_TEMPLATE/bug.yml" => FORM,
  ".github/ISSUE_TEMPLATE/task.md" => TASK,
  ".github/ISSUE_TEMPLATE/config.yml" => CONFIG,
  "profile/README.md" => "# Profile\n\nSee [the guide](../docs/guide.md).\n",
  "docs/guide.md" => "# Guide\n",
}.freeze

CASES = [
  ["bad YAML", { ".github/ISSUE_TEMPLATE/bug.yml" => "name: [unclosed\n" }, /bug\.yml: YAML does not parse/],
  ["a form with no body", { ".github/ISSUE_TEMPLATE/bug.yml" => "name: Bug\ndescription: Broken\n" },
   /bug\.yml: 'body' must be a non-empty list/],
  ["a duplicate id", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM + "  - type: input\n    id: what\n    attributes:\n      label: Again\n" },
   /id 'what' is used twice/],
  ["an ended quarter", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM + "  - type: dropdown\n    id: quarter\n    attributes:\n      label: Quarter\n      options:\n        - Q4 2020\n        - Later\n" },
   /option 'Q4 2020' is a quarter that has ended/],
  ["a non-https contact link", { ".github/ISSUE_TEMPLATE/config.yml" => CONFIG.sub("https://", "http://") },
   /contact_links\[0\]: url must start with https:\/\//],
  ["a missing linked file", { "docs/guide.md" => nil }, /profile\/README\.md: links to '\.\.\/docs\/guide\.md', which does not exist/],
  ["a past quarter option",
   { ".github/ISSUE_TEMPLATE/bug.yml" => FORM + "  - type: dropdown\n    id: quarter\n    attributes:\n      label: Target quarter\n" \
                                                "      options:\n        - Q1 2027\n        - Q2 2027\n" },
   /option 'Q1 2027' is a past quarter \(the current quarter is Q2 2027\)/, { "CHECK_REPO_TODAY" => "2027-04-01" }],
  # Issue forms
  ["a form that is not a mapping", { ".github/ISSUE_TEMPLATE/bug.yml" => "- Bug\n" }, /bug\.yml: issue form must be a mapping/],
  ["a form without a description", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM.sub("description: Something is broken\n", "") },
   /bug\.yml: 'description' must be a non-empty string/],
  ["a bad field type", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM.sub("type: textarea", "type: textbox") },
   /bug\.yml: body\[1\]: 'type' must be one of markdown, textarea, input, dropdown, checkboxes/],
  ["a field whose attributes are not a mapping", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM + "  - type: input\n    attributes: Name\n" },
   /bug\.yml: body\[2\]: 'attributes' must be a mapping/],
  ["a markdown field without value", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM.sub("value: Thanks for the report.", "value: ''") },
   /bug\.yml: body\[0\]: markdown needs 'attributes\.value'/],
  ["a field without label", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM.sub("label: What happened", "placeholder: Tell us") },
   /bug\.yml: body\[1\]: textarea needs 'attributes\.label'/],
  ["a bad id", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM.sub("id: what", "id: what happened") },
   /bug\.yml: body\[1\]: id 'what happened' may only use letters, digits, - and _/],
  ["an empty dropdown", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM + "  - type: dropdown\n    attributes:\n      label: Area\n      options: []\n" },
   /bug\.yml: body\[2\]: dropdown needs a non-empty 'attributes\.options' list/],
  ["checkboxes without labels", { ".github/ISSUE_TEMPLATE/bug.yml" => FORM + "  - type: checkboxes\n    attributes:\n      label: Checks\n      options:\n        - required: true\n" },
   /bug\.yml: body\[2\]: checkboxes need 'attributes\.options', each with a 'label'/],
  # Issue chooser config
  ["a config that is not a mapping", { ".github/ISSUE_TEMPLATE/config.yml" => "- blank\n" }, /config\.yml: must be a mapping/],
  ["blank_issues_enabled not true/false", { ".github/ISSUE_TEMPLATE/config.yml" => CONFIG.sub("blank_issues_enabled: false", "blank_issues_enabled: maybe") },
   /config\.yml: 'blank_issues_enabled' must be true or false/],
  ["a contact link that is not a mapping", { ".github/ISSUE_TEMPLATE/config.yml" => CONFIG + "  - https://example.com\n" },
   /config\.yml: contact_links\[1\]: must be a mapping/],
  ["a contact link without about", { ".github/ISSUE_TEMPLATE/config.yml" => CONFIG.sub("    about: Where to ask\n", "") },
   /config\.yml: contact_links\[0\]: 'about' must be a non-empty string/],
  # Markdown issue templates
  ["a Markdown template without front matter", { ".github/ISSUE_TEMPLATE/task.md" => "# Task\n" },
   /task\.md: must start with a --- front matter block/],
  ["Markdown front matter that does not parse", { ".github/ISSUE_TEMPLATE/task.md" => TASK.sub("labels: [task]", "labels: [task") },
   /task\.md: front matter YAML does not parse/],
  ["Markdown front matter that is not a mapping", { ".github/ISSUE_TEMPLATE/task.md" => "---\n- Task\n---\n" },
   /task\.md: front matter must be a mapping/],
  ["a Markdown template without about", { ".github/ISSUE_TEMPLATE/task.md" => TASK.sub("about: A piece of work\n", "") },
   /task\.md: 'about' must be a non-empty string/],
  ["an unknown issue type", { ".github/ISSUE_TEMPLATE/task.md" => TASK.sub("type: Task", "type: Chore") },
   /task\.md: type 'Chore' is not one of the organisation's issue types/],
  ["labels that are not a list", { ".github/ISSUE_TEMPLATE/task.md" => TASK.sub("labels: [task]", "labels: task") },
   /task\.md: 'labels' must be a list of strings/],
  # Profile
  ["a missing profile/README.md", { "profile/README.md" => nil },
   /profile\/README\.md is missing/],
].freeze

def run_on(files, env = {})
  Dir.mktmpdir("check-repo-test-") do |dir|
    files.each do |path, text|
      next if text.nil?
      full = File.join(dir, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, text)
    end
    out, status = Open3.capture2e(env, RbConfig.ruby, CHECKER, dir)
    [out, status.exitstatus]
  end
end

pass = 0
fail = 0
report = lambda do |name, ok, detail|
  if ok
    pass += 1
    puts "ok   #{name}"
  else
    fail += 1
    puts "FAIL #{name}\n#{detail.gsub(/^/, '     ')}"
  end
end

out, code = run_on(CLEAN)
report.("a clean folder passes", code.zero? && out.include?("0 fail"), "exit #{code}\n#{out}")
CASES.each do |name, change, message, env = {}|
  out, code = run_on(CLEAN.merge(change), env)
  report.("#{name} fails with its message", code == 1 && out.match?(message), "exit #{code}\n#{out}")
end

puts "check-repo-test: #{pass} pass, #{fail} fail"
exit(fail.zero? ? 0 : 1)
