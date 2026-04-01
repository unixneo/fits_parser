# frozen_string_literal: true

require_relative "test_helper"

class FitsParserTest < Minitest::Test
  BLOCK_SIZE = 2880
  CARD_SIZE = 80

  def test_parse_hdus_and_bintable
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.fit")
      File.binwrite(path, build_sample_fits)

      FitsParser.open(path) do |parser|
        hdus = parser.parse_hdus

        assert_equal 2, hdus.length

        primary = hdus[0]
        assert_nil primary[:header]["XTENSION"]
        assert_equal true, primary[:header]["SIMPLE"]
        assert_equal 0, primary[:header]["NAXIS"]

        table_hdu = hdus[1]
        assert_equal "BINTABLE", table_hdu[:header]["XTENSION"]
        assert_equal 2, table_hdu[:header]["TFIELDS"]

        table = parser.read_bintable(table_hdu)
        assert_equal 2, table[:columns].length
        assert_equal "ID", table[:columns][0][:name]
        assert_equal "J", table[:columns][0][:form]
        assert_equal "NAME", table[:columns][1][:name]
        assert_equal "4A", table[:columns][1][:form]

        assert_equal 1, table[:rows].length
        assert_equal 42, table[:rows][0]["ID"]
        assert_equal "ABCD", table[:rows][0]["NAME"]
      end
    end
  end

  private

  def build_sample_fits
    primary_cards = [
      card("SIMPLE", true),
      card("BITPIX", 8),
      card("NAXIS", 0),
      end_card
    ]

    table_cards = [
      card("XTENSION", "BINTABLE"),
      card("BITPIX", 8),
      card("NAXIS", 2),
      card("NAXIS1", 8),
      card("NAXIS2", 1),
      card("PCOUNT", 0),
      card("GCOUNT", 1),
      card("TFIELDS", 2),
      card("TTYPE1", "ID"),
      card("TFORM1", "J"),
      card("TTYPE2", "NAME"),
      card("TFORM2", "4A"),
      end_card
    ]

    row = [42].pack("l>") + "ABCD"

    primary_header = pad_to_block(primary_cards.join)
    table_header = pad_to_block(table_cards.join)
    table_data = pad_to_block(row)

    primary_header + table_header + table_data
  end

  def card(key, value)
    key_field = key.ljust(8)
    value_field = case value
                  when String
                    "'#{value}'"
                  when true
                    "T"
                  when false
                    "F"
                  else
                    value.to_s
                  end

    "#{key_field}= #{value_field}".ljust(CARD_SIZE)
  end

  def end_card
    "END".ljust(CARD_SIZE)
  end

  def pad_to_block(str)
    rem = str.bytesize % BLOCK_SIZE
    return str if rem.zero?

    str + (" " * (BLOCK_SIZE - rem))
  end
end
