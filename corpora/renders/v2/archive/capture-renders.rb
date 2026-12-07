# frozen_string_literal: true

# Produces corpora/renders/v2 rows: the MathML, LaTeX, HTML and Unicode
# renders of every input in corpora/renders/inputs.txt, one JSON object per
# line on stdout, in file order. Run with unitsml-ruby loadable, twice, in
# separate processes; the payloads must be byte-equal. The `asciimath` and
# `xml` columns of the same inputs are frozen in corpora/renders/
# expected-renders.json (generation 1) and are not re-captured here.
#
#   ruby capture-renders.rb > renders-<unitsml-version>-run-a.jsonl
require "json"
require "unitsml"

inputs = File.readlines(File.join(__dir__, "..", "..", "inputs.txt"), encoding: "utf-8")
  .map(&:strip)
  .reject { |line| line.empty? || line.start_with?("#") }

inputs.each do |input|
  row = { "input" => input }
  begin
    formula = Unitsml::Parser.new(input).parse
    row["kind"] = "render"
    row["renders"] = {
      "mathml" => formula.to_mathml,
      "latex" => formula.to_latex,
      "html" => formula.to_html,
      "unicode" => formula.to_unicode,
    }
  rescue StandardError => e
    row["kind"] = "ruby_error"
    row["error_class"] = e.class.name
    row["error_message"] = e.message
  end
  puts JSON.generate(row)
end
