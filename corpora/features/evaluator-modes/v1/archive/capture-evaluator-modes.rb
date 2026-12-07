# frozen_string_literal: true

# Produces corpora/features/evaluator-modes/v1 rows (plurimath#543): one
# expression per row, evaluated under the approximate or the strict mode, with
# the accuracy boundary records and the strict-mode residual tree. Run with
# plurimath loadable; the payload is JSON lines on stdout, in case order.
#
#   ruby capture-evaluator-modes.rb > evaluator-modes-<head>.jsonl
require "bigdecimal"
require "json"
require "plurimath"

# Numeric leaves are encoded so neither a binary float nor a decimal context
# is implicit: Rational as numerator/denominator strings, Float as its IEEE
# binary64 bits, BigDecimal as its exact decimal text, Integer as itself.
def encode(value)
  case value
  when true, false, nil, Integer, String then value
  when Symbol then value.to_s
  when Rational then { "rational" => [value.numerator.to_s, value.denominator.to_s] }
  when Float then { "binary64" => [value].pack("G").unpack1("H*") }
  when BigDecimal then { "decimal" => value.to_s("F") }
  when Array then value.map { |item| encode(item) }
  when Hash then value.to_h { |key, item| [key.to_s, encode(item)] }
  else raise "unencoded #{value.class}"
  end
end

def decimal(text) = BigDecimal(text)

CASES = [
  { id: "exact-sqrt-power", family: "exact", formula: "sqrt(4) + 2^-2", bindings: {}, mode: :approximate },
  { id: "exact-sqrt-power-strict", family: "exact", formula: "sqrt(4) + 2^-2", bindings: {}, mode: :strict },
  { id: "exact-power-strict", family: "exact", formula: "2^-2", bindings: {}, mode: :strict },
  { id: "decimal-place-sum", family: "decimal_places", formula: "x + y",
    bindings: { x: decimal("123.4"), y: decimal("0.567") }, mode: :approximate },
  { id: "decimal-place-sum-exact-operand", family: "decimal_places", formula: "x + y",
    bindings: { x: decimal("1.23"), y: Rational(1, 2) }, mode: :approximate },
  { id: "divide-crossing", family: "approximate_crossing", formula: "1/3", bindings: {}, mode: :approximate },
  { id: "decimal-literals", family: "approximate_crossing", formula: "0.1 + 0.2", bindings: {}, mode: :approximate },
  { id: "sin-deferred", family: "strict_deferral", formula: "sin(x)", bindings: { x: 0 }, mode: :strict },
  { id: "partial-fold", family: "strict_residual", formula: "sin(x) + 2^-2", bindings: { x: 0 }, mode: :strict },
  { id: "irrational-root", family: "strict_deferral", formula: "2^0.5", bindings: {}, mode: :strict },
  { id: "limited-binding-strict", family: "accuracy_classes", formula: "sin(x)", bindings: { x: 1.5 }, mode: :strict },
  { id: "exact-string-binding-strict", family: "accuracy_classes", formula: "x * 2", bindings: { x: "0.5" }, mode: :strict },
  { id: "division-by-zero", family: "typed_refusal", formula: "1/0", bindings: {}, mode: :approximate },
].freeze

CASES.each do |test|
  row = {
    "id" => test.fetch(:id),
    "family" => test.fetch(:family),
    "formula" => test.fetch(:formula),
    "bindings" => encode(test.fetch(:bindings)),
    "mode" => test.fetch(:mode).to_s,
  }
  begin
    result = Plurimath::Math.parse(test.fetch(:formula), :asciimath)
      .evaluate(test.fetch(:bindings), mode: test.fetch(:mode))
    row["outcome"] = result.deferred? ? "deferred" : "ok"
    row["value"] = encode(result.value) unless result.deferred?
    row["exact"] = result.exact?
    row["boundaries"] = result.boundaries.map { |boundary| encode(boundary) }
    row["unevaluated"] = result.unevaluated
    row["residual_tree"] = result.residual_tree&.to_asciimath
  rescue StandardError => error
    row["outcome"] = "raised"
    row["error_class"] = error.class.name
  end
  puts JSON.generate(row)
end
