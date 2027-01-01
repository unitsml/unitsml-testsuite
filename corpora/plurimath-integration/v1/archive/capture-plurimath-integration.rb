# frozen_string_literal: true

# Deterministic producer for the UnitsML <-> Plurimath integration contract.
#
# Run under a bundle carrying unitsml, plurimath, unitsdb, mml and omml:
#
#   bundle exec ruby corpora/plurimath-integration/v1/archive/capture-plurimath-integration.rb OUT.json
#
# Options are engine-neutral JSON. A JSON object with the single key "symbol"
# encodes a Ruby Symbol in the producer (used for unitsml[:multiplier] :space
# and :nospace); every other value is passed through unchanged.

require "json"
require "open3"
require "rbconfig"
require "plurimath"
require "unitsml"

WRITERS = %w[asciimath latex unicodemath html mathml omml].freeze

CASES = [
  {
    "id" => "basic-m",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "m" },
    "options" => {},
  },
  {
    "id" => "compound-kg-m-s-2",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "kg*m/s^2" },
    "options" => {},
  },
  {
    "id" => "prefix-um",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "um" },
    "options" => {},
  },
  {
    "id" => "solidus-km-h",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "km/h" },
    "options" => {},
  },
  {
    "id" => "fenced-mol-m2-s",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "mol/(m^2*s)" },
    "options" => {},
  },
  {
    "id" => "affine-degc",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "degC" },
    "options" => {},
  },
  {
    "id" => "compat-degk",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "degK" },
    "options" => {},
  },
  {
    "id" => "plane-angle-deg",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "deg" },
    "options" => {},
  },
  {
    "id" => "explicit-parens-mm-s-neg2",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "mm*s^((-2))" },
    "options" => {},
  },
  {
    "id" => "regression-issue-343",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "kg^((-1))*m^((-3))*s^4*A^2" },
    "options" => {},
  },
  {
    "id" => "prefix-only-k",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "k-" },
    "options" => {},
  },
  {
    "id" => "dimension-dim-l",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "dim_L" },
    "options" => {},
  },
  {
    "id" => "extra-name-um",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "unitsml(um, name: micro meter)" },
    "options" => {},
  },
  {
    "id" => "extra-symbol-cd-sr-m-neg2",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "unitsml(cd*sr*m^(-2),symbol:cd cdot sr cdot m^(-2))" },
    "options" => {},
  },
  {
    "id" => "extra-value-degc",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "unitsml(degC, value: 30.2)" },
    "options" => {},
  },
  {
    "id" => "extra-quantity-name-symbol-force",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "unitsml(kg*m/s^2, quantity: force, name: newton, symbol: N)" },
    "options" => {},
  },
  {
    "id" => "extra-multiplier-solidus-km-h",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "unitsml(km/h, multiplier: /)" },
    "options" => {},
  },
  {
    "id" => "nist-faraday",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "faraday" },
    "options" => {},
  },
  {
    "id" => "nist-rpm",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "rpm" },
    "options" => {},
  },
  {
    "id" => "nist-ksi",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "ksi" },
    "options" => {},
  },
  {
    "id" => "nist-ohm-centimeter",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "ohm_centimeter" },
    "options" => {},
  },
  {
    "id" => "nist-perm-inch-0c",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "perm_inch_0c" },
    "options" => {},
  },
  {
    "id" => "options-xml-true-kg-m-s-2",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "kg*m/s^2" },
    "options" => { "unitsml" => { "xml" => true } },
  },
  {
    "id" => "options-xml-true-faraday",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "faraday" },
    "options" => { "unitsml" => { "xml" => true } },
  },
  {
    "id" => "options-xml-false-degc-value",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "unitsml(degC, value: 30.2)" },
    "options" => { "unitsml" => { "xml" => false } },
  },
  {
    "id" => "options-multiplier-space-kg-m-s-2",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "kg*m/s^2" },
    "options" => { "unitsml" => { "multiplier" => { "symbol" => "space" } } },
  },
  {
    "id" => "options-multiplier-solidus-km-h",
    "kind" => "parse_render",
    "input" => { "notation" => "unitsml", "text" => "km/h" },
    "options" => { "unitsml" => { "multiplier" => "/" } },
  },
  {
    "id" => "ractor-compound-kg-m-s-2",
    "kind" => "ractor",
    "input" => { "notation" => "unitsml", "text" => "kg*m/s^2" },
    "options" => {},
    "warmup" => "Unitsml.warm_for_ractors!(plurimath: true)",
    "check" => "main_and_worker_equal_expected",
  },
].freeze

ERROR_CASES = [
  {
    "id" => "error-unreadable-unitsml",
    "kind" => "error",
    "operation" => "plurimath_parse",
    "input" => { "notation" => "unitsml", "text" => "v" },
  },
  {
    "id" => "error-unreadable-asciimath-unitsml",
    "kind" => "error",
    "operation" => "plurimath_parse",
    "input" => { "notation" => "asciimath", "text" => '0.5 "unitsml(v)"' },
  },
  {
    "id" => "error-missing-plurimath",
    "kind" => "error",
    "operation" => "unitsml_to_plurimath",
    "input" => { "notation" => "unitsml", "text" => "m" },
  },
].freeze

module IntegrationCapture
  module_function

  def decode_options(value)
    case value
    when Hash
      if value.keys == ["symbol"] && value["symbol"].is_a?(String)
        value["symbol"].to_sym
      else
        value.each_with_object({}) do |(key, child), out|
          out[key.to_sym] = decode_options(child)
        end
      end
    when Array
      value.map { |child| decode_options(child) }
    else
      value
    end
  end

  def writers(formula, options)
    WRITERS.each_with_object({}) do |writer, out|
      out[writer] = formula.public_send(:"to_#{writer}", **options)
    end
  end

  def mathml_with_unitsml_xml(formula)
    formula.to_mathml(unitsml: { xml: true })
  end

  def capture_parse_render(input, options)
    text = input.fetch("text")
    raise "expected unitsml notation" unless input.fetch("notation") == "unitsml"

    formula = Plurimath::Math.parse(text, :unitsml)
    decoded = decode_options(options)
    expected_formula = {
      "writers" => writers(formula, decoded),
      "mathml_with_unitsml_xml" => mathml_with_unitsml_xml(formula),
    }
    unitsml_formula = Unitsml.parse(text)
    roundtrip_source = unitsml_formula.to_mathml
    roundtrip = Plurimath::Math.parse(roundtrip_source, :mathml)
    {
      "unitsml_xml" => unitsml_formula.to_xml,
      "plurimath" => expected_formula,
      "mathml_roundtrip" => {
        "writers" => writers(roundtrip, {}),
      },
    }
  end

  def capture_error(case_row)
    operation = case_row.fetch("operation")
    input = case_row.fetch("input")
    expected = if operation == "unitsml_to_plurimath"
               missing_plurimath_error
             else
               unreadable_unitsml_error(input)
             end
    {
      "id" => case_row.fetch("id"),
      "kind" => "error",
      "operation" => operation,
      "input" => input,
      "expected" => expected,
    }
  end

  def unreadable_unitsml_error(input)
    notation = input.fetch("notation").to_sym
    text = input.fetch("text")
    error = begin
      Plurimath::Math.parse(text, notation)
      nil
    rescue StandardError => e
      e
    end
    raise "expected #{input.inspect} to raise" unless error
    raise "unexpected error class #{error.class}" unless error.class.name == "Plurimath::Math::UnitsmlParseError"
    raise "unexpected superclass #{error.class.superclass}" unless error.class.superclass.name == "Plurimath::Math::ParseError"

    unitsml_error = begin
      Unitsml.parse("v")
      nil
    rescue StandardError => e
      e
    end
    raise "expected Unitsml.parse('v') to raise" unless unitsml_error
    raise "unexpected unitsml error #{unitsml_error.class}" unless unitsml_error.class.name == "Unitsml::Errors::ParseError"

    {
      "error_class" => error.class.name,
      "error_superclass" => error.class.superclass.name,
      "unitsml_error_class" => unitsml_error.class.name,
    }
  end

  def missing_plurimath_error
    probe = <<~'RUBY'
      require "json"
      require "unitsml"
      module Kernel
        alias_method :__integration_orig_require, :require
        private
        def require(name)
          raise LoadError, "cannot load such file -- plurimath" if name == "plurimath"
          __integration_orig_require(name)
        end
      end
      Object.send(:remove_const, :Plurimath) if Object.const_defined?(:Plurimath)
      begin
        Unitsml.parse("m").to_plurimath
        puts JSON.generate({ "class" => nil })
      rescue StandardError => e
        puts JSON.generate({ "class" => e.class.name })
      end
    RUBY
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-e", probe)
    raise "missing-plurimath probe failed: #{stderr}" unless status.success?
    actual = JSON.parse(stdout).fetch("class")
    raise "unexpected missing-plurimath class #{actual.inspect}" unless actual == "Unitsml::Errors::PlurimathLoadError"

    { "error_class" => actual }
  end

  def capture_ractor(case_row)
    input = case_row.fetch("input")
    options = case_row.fetch("options")
    expected = capture_parse_render(input, options)
    Unitsml.warm_for_ractors!(plurimath: true)
    text = input.fetch("text")
    main_result = capture_parse_render(input, options)
    raise "main result differs after warmup for #{case_row['id']}" unless main_result == expected

    ractor = Ractor.new(text) do |worker_text|
      formula = Plurimath::Math.parse(worker_text, :unitsml)
      out = {
        "writers" => %w[asciimath latex unicodemath html mathml omml].each_with_object({}) do |writer, acc|
          acc[writer] = formula.public_send(:"to_#{writer}")
        end,
        "mathml_with_unitsml_xml" => formula.to_mathml(unitsml: { xml: true }),
      }
      Ractor.make_shareable(out)
    end
    worker_result = ractor.respond_to?(:value) ? ractor.value : ractor.take
    worker_expected = expected.fetch("plurimath")
    raise "worker Ractor result differs for #{case_row['id']}" unless worker_result == worker_expected

    {
      "id" => case_row.fetch("id"),
      "kind" => "ractor",
      "input" => input,
      "options" => options,
      "warmup" => case_row.fetch("warmup"),
      "check" => case_row.fetch("check"),
      "expected" => {
        "unitsml_xml" => expected.fetch("unitsml_xml"),
        "plurimath" => expected.fetch("plurimath"),
        "mathml_roundtrip" => expected.fetch("mathml_roundtrip"),
      },
    }
  end

  def unavailable_writers
    formula = Plurimath::Math.parse("m", :unitsml)
    %w[openmath content_mathml].to_h do |writer|
      error = begin
        formula.public_send(:"to_#{writer}")
        nil
      rescue StandardError => e
        e
      end
      raise "expected #{writer} to be unavailable for UnitsML nodes" unless error

      [writer, error.class.name]
    end
  end

  def producer
    versions = %w[plurimath unitsml unitsdb mml omml].to_h do |name|
      spec = Gem.loaded_specs.fetch(name)
      [name, spec.version.to_s]
    end
    {
      "ruby" => RUBY_VERSION,
      "platform" => RUBY_PLATFORM,
      "gems" => versions,
    }
  end

  def capture
    rows = CASES.map do |case_row|
      payload = case_row["kind"] == "ractor" ? capture_ractor(case_row) : begin
        {
          "id" => case_row.fetch("id"),
          "kind" => "parse_render",
          "input" => case_row.fetch("input"),
          "options" => case_row.fetch("options"),
          "expected" => capture_parse_render(case_row.fetch("input"), case_row.fetch("options")),
        }
      end
      payload
    end
    rows.concat(ERROR_CASES.map { |case_row| capture_error(case_row) })
    {
      "schema" => "unitsml-plurimath-integration/v1",
      "producer" => producer,
      "writers" => WRITERS,
      "unavailable_writers" => unavailable_writers,
      "cases" => rows,
    }
  end
end

output = ARGV.fetch(0) { abort "usage: capture-plurimath-integration.rb OUT.json" }
File.write(output, "#{JSON.pretty_generate(IntegrationCapture.capture)}\n")
