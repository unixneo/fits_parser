# frozen_string_literal: true

# Minimal FITS parser for astronomy .fit/.fits files.
# Reads:
# - primary/header HDUs
# - basic keyword values
# - BINTABLE metadata
#
# This is not a full FITS implementation, but it provides a practical skeleton.
class FitsParser
  CARD_SIZE = 80
  BLOCK_SIZE = 2880

  def initialize(path)
    @io = File.open(path, "rb")
  end

  def self.open(path)
    parser = new(path)
    return parser unless block_given?

    begin
      yield parser
    ensure
      parser.close
    end
  end

  def close
    @io&.close
  end

  def parse_hdus
    hdus = []

    until @io.eof?
      start_pos = @io.pos
      header_cards = read_header_cards
      break if header_cards.empty?

      header = cards_to_hash(header_cards)
      data_pos = @io.pos

      data_size = hdu_data_size(header)
      hdus << {
        start_pos: start_pos,
        header: header,
        data_pos: data_pos,
        data_size: data_size
      }

      skip_padded_data(data_size)
      break if @io.eof?
    end

    hdus
  end

  def read_bintable(hdu)
    columns = bintable_columns(hdu)
    data_rows = each_bintable_row(hdu).to_a

    {
      columns: columns,
      rows: data_rows
    }
  end

  def bintable_columns(hdu)
    header = hdu[:header]
    raise "Not a BINTABLE HDU" unless header["XTENSION"] == "BINTABLE"

    tfields = integer_value(header["TFIELDS"])
    (1..tfields).map do |i|
      {
        index: i,
        name: string_value(header["TTYPE#{i}"]),
        form: string_value(header["TFORM#{i}"])
      }
    end
  end

  def each_bintable_row(hdu)
    return enum_for(:each_bintable_row, hdu) unless block_given?

    header = hdu[:header]
    raise "Not a BINTABLE HDU" unless header["XTENSION"] == "BINTABLE"

    rows = integer_value(header["NAXIS2"])
    rowlen = integer_value(header["NAXIS1"])
    columns = bintable_columns(hdu)

    @io.seek(hdu[:data_pos])

    rows.times do
      row_bytes = @io.read(rowlen)
      raise "Short BINTABLE row" if row_bytes.nil? || row_bytes.bytesize != rowlen

      yield parse_bintable_row(row_bytes, columns)
    end
  end

  private

  def read_header_cards
    cards = []

    loop do
      card = @io.read(CARD_SIZE)
      break unless card
      raise "Short FITS card" if card.bytesize != CARD_SIZE

      cards << card
      if card.start_with?("END")
        pad_after_end(cards.length)
        return cards
      end
    end

    cards
  end

  def pad_after_end(card_count)
    header_bytes = card_count * CARD_SIZE
    padded = ((header_bytes + BLOCK_SIZE - 1) / BLOCK_SIZE) * BLOCK_SIZE
    extra = padded - header_bytes
    @io.seek(extra, IO::SEEK_CUR) if extra.positive?
  end

  def cards_to_hash(cards)
    hash = {}

    cards.each do |card|
      key = card[0, 8].strip
      next if key.empty? || key == "END"

      if card[8] == "="
        raw = card[10, 70]
        value_part = raw.split("/", 2).first&.rstrip
        hash[key] = parse_value(value_part)
      else
        hash[key] = true
      end
    end

    hash
  end

  def parse_value(v)
    return nil if v.nil?

    v = v.strip
    return nil if v.empty?

    if v.start_with?("'")
      v.sub(/^'/, "").sub(/'\s*$/, "").rstrip
    elsif v == "T"
      true
    elsif v == "F"
      false
    elsif v.match?(/\A[+-]?\d+\z/)
      v.to_i
    elsif v.match?(/\A[+-]?(?:\d+\.\d*|\.\d+)(?:[EeDd][+-]?\d+)?\z/) || v.match?(/\A[+-]?\d+[EeDd][+-]?\d+\z/)
      v.tr("Dd", "Ee").to_f
    else
      v
    end
  end

  def hdu_data_size(header)
    # IMAGE HDU
    if header["XTENSION"].nil?
      bitpix = integer_value(header["BITPIX"])
      naxis = integer_value(header["NAXIS"])
      dims = (1..naxis).map { |i| integer_value(header["NAXIS#{i}"]) }
      return 0 if naxis.zero?

      bytes_per_pixel = bitpix.abs / 8
      dims.inject(1, :*) * bytes_per_pixel
    else
      case header["XTENSION"]
      when "BINTABLE", "TABLE"
        integer_value(header["NAXIS1"]) * integer_value(header["NAXIS2"])
      else
        naxis = integer_value(header["NAXIS"])
        dims = (1..naxis).map { |i| integer_value(header["NAXIS#{i}"]) }
        bitpix = integer_value(header["BITPIX"])
        bytes_per_pixel = bitpix.abs / 8
        dims.inject(1, :*) * bytes_per_pixel
      end
    end
  end

  def skip_padded_data(data_size)
    padded = ((data_size + BLOCK_SIZE - 1) / BLOCK_SIZE) * BLOCK_SIZE
    @io.seek(padded, IO::SEEK_CUR)
  end

  def integer_value(v)
    Integer(v)
  end

  def string_value(v)
    v.to_s
  end

  # Very minimal BINTABLE row parser.
  # Extend this for more FITS TFORM types as needed.
  def parse_bintable_row(row_bytes, columns)
    offset = 0

    columns.each_with_object({}) do |col, row|
      form = col[:form]

      value, consumed = parse_tform_value(row_bytes, offset, form)
      row[col[:name]] = value
      offset += consumed
    end
  end

  def parse_tform_value(buf, offset, form)
    # examples: "E", "D", "J", "K", "10A"
    m = form.match(/\A(\d*)([A-Z])\z/)
    raise "Unsupported TFORM: #{form}" unless m

    repeat = m[1].empty? ? 1 : m[1].to_i
    code = m[2]

    case code
    when "A"
      bytes = buf.byteslice(offset, repeat)
      [bytes.to_s.rstrip, repeat]
    when "B"
      vals = buf.byteslice(offset, repeat).bytes
      [repeat == 1 ? vals[0] : vals, repeat]
    when "I" # 16-bit signed big-endian
      vals = repeat.times.map { |i| buf.byteslice(offset + i * 2, 2).unpack1("s>") }
      [repeat == 1 ? vals[0] : vals, repeat * 2]
    when "J" # 32-bit signed big-endian
      vals = repeat.times.map { |i| buf.byteslice(offset + i * 4, 4).unpack1("l>") }
      [repeat == 1 ? vals[0] : vals, repeat * 4]
    when "K" # 64-bit signed big-endian
      vals = repeat.times.map { |i| buf.byteslice(offset + i * 8, 8).unpack1("q>") }
      [repeat == 1 ? vals[0] : vals, repeat * 8]
    when "E" # 32-bit float big-endian
      vals = repeat.times.map { |i| buf.byteslice(offset + i * 4, 4).unpack1("g") }
      [repeat == 1 ? vals[0] : vals, repeat * 4]
    when "D" # 64-bit float big-endian
      vals = repeat.times.map { |i| buf.byteslice(offset + i * 8, 8).unpack1("G") }
      [repeat == 1 ? vals[0] : vals, repeat * 8]
    else
      raise "Unsupported FITS TFORM code: #{code}"
    end
  end
end
