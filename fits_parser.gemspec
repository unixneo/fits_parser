# frozen_string_literal: true

require_relative "lib/fits_parser/version"

Gem::Specification.new do |spec|
  spec.name = "fits_parser"
  spec.version = FitsParser::VERSION
  spec.authors = ["Tim Bass"]
  spec.email = ["tim@unix.com"]

  spec.summary = "Minimal FITS (.fit/.fits) parser for astronomy data"
  spec.description = "A lightweight Ruby parser for FITS files with header/HDU parsing and basic BINTABLE support."
  spec.homepage = "https://github.com/unixneo/fits_parser"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/releases"
  spec.metadata["citation_doi"] = "10.5281/zenodo.19363404"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*.rb", "bin/*", "README.md", "LICENSE.txt", "CITATION.cff"]
  end
  spec.bindir = "bin"
  spec.executables = ["fits-parser"]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "minitest", "~> 5.0"
  spec.add_development_dependency "rake", "~> 13.0"
end
