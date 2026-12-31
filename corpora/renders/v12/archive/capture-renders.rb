# frozen_string_literal: true

# Captures every render of the generation's inputs.txt, one JSON object per
# line on stdout, in file order. Run with unitsml-ruby loadable, twice, in
# separate processes; the payloads must be byte-equal. A row is:
#   kind "render"     — the seven render columns (norm_text, asciimath, xml,
#                       mathml, latex, html, unicode);
#   kind "refusal"    — a typed unitsml refusal (Unitsml::Errors::*): the
#                       error_class is frozen and replayed;
#   kind "ruby_error" — any other error (pre-existing renders only).
#
#   ruby capture-renders.rb [inputs-file] > renders-run-a.jsonl
require "json"
require "unitsml"

inputs_file = ARGV[0] || File.join(__dir__, "..", "inputs.txt")
inputs = File.readlines(inputs_file, encoding: "utf-8")
  .map(&:strip)
  .reject { |line| line.empty? || line.start_with?("#") }

inputs.each do |input|
  row = { "input" => input }
  begin
    formula = Unitsml::Parser.new(input).parse
    row["kind"] = "render"
    row["renders"] = {
      "norm_text" => formula.norm_text,
      "asciimath" => formula.to_asciimath,
      "xml" => formula.to_xml,
      "mathml" => formula.to_mathml,
      "latex" => formula.to_latex,
      "html" => formula.to_html,
      "unicode" => formula.to_unicode,
    }
  rescue StandardError => e
    row["kind"] = if e.is_a?(Unitsml::Errors::BaseError)
                    "refusal"
                  else
                    "ruby_error"
                  end
    row["error_class"] = e.class.name
    row["error_message"] = e.message
  end
  puts JSON.generate(row)
end
