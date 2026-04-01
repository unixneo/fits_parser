# fits_parser

A minimal Ruby gem to parse astronomy FITS files (`.fit` / `.fits`).

## Features

- Parse FITS HDUs and headers.
- Convert common FITS header value types (string, bool, int, float).
- Read basic BINTABLE metadata and rows for common `TFORM` codes (`A`, `B`, `I`, `J`, `K`, `E`, `D`).

## Install

```bash
gem build fits_parser.gemspec
gem install ./fits_parser-0.1.0.gem
```

## Usage

```ruby
require "fits_parser"

parser = FitsParser.new("/path/to/file.fit")
hdus = parser.parse_hdus

table_hdu = hdus.find { |h| h[:header]["XTENSION"] == "BINTABLE" }
if table_hdu
  table = parser.read_bintable(table_hdu)
  p table[:columns]
  p table[:rows].first
end

parser.close
```

Using block form:

```ruby
FitsParser.open("/path/to/file.fits") do |parser|
  p parser.parse_hdus
end
```

## CLI

```bash
bin/fits-parser /path/to/file.fit
```

Prints a JSON summary of HDUs.

## Notes

- FITS is broad; this gem intentionally implements a practical subset.
- Variable-length arrays and many advanced FITS conventions are not yet supported.
