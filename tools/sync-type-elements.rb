#!/usr/bin/env ruby
# frozen_string_literal: true

# Sync interchangeable typewriter type elements & shuttles from Erik's Google Sheets
# into _data/type_elements.yml using strict public-field allowlists:
#
#   1. Regular IBM Selectric I/II & III elements ("Catalog" tab)
#      Spreadsheet: 1wqjhT-GR2QlXTzBEotTYeQajdudQf2agM3GXkM7OcqU
#   2. IBM Selectric Composer elements ("IBM Selectric Composer type elements" tab)
#      Spreadsheet: 1wqjhT-GR2QlXTzBEotTYeQajdudQf2agM3GXkM7OcqU
#   3. Hammond & Varityper shuttles/fonts ("Catalog" tab)
#      Spreadsheet: 1xyGVWwPpPKMqFB0QrA3HEpd8jREhGjnIt6W1UPlgSQ8
#
# Private columns (storage box/machine Location, Acquired date, seller/provenance From,
# eBay lot/sighting columns, and unpurchased auction scratchpads) are NEVER exported.
#
# Usage:
#   ruby tools/sync-type-elements.rb
#   ruby tools/sync-type-elements.rb --audit

require 'yaml'
require 'json'
require 'open3'
require 'optparse'
require 'fileutils'

ROOT = File.expand_path('..', __dir__)
OUT_YML = File.join(ROOT, '_data', 'type_elements.yml')

IBM_SPREADSHEET_ID = '1wqjhT-GR2QlXTzBEotTYeQajdudQf2agM3GXkM7OcqU'
IBM_SELECTRIC_TAB = 'Catalog'
IBM_COMPOSER_TAB = 'IBM Selectric Composer type elements'

SHUTTLES_SPREADSHEET_ID = '1xyGVWwPpPKMqFB0QrA3HEpd8jREhGjnIt6W1UPlgSQ8'
SHUTTLES_TAB = 'Catalog'

COMPOSER_STYLE_LABELS = {
  'L' => 'Light',
  'M' => 'Medium',
  'I' => 'Italic',
  'MI' => 'Medium Italic',
  'B' => 'Bold',
  'BI' => 'Bold Italic',
  'LC' => 'Light Condensed',
  'MC' => 'Medium Condensed',
  'MIC' => 'Medium Italic Condensed',
  'BC' => 'Bold Condensed',
  'F' => 'Fractions',
  'G' => 'Greek',
  'T' => 'Technical'
}.freeze

SHUTTLE_TYPEFACE_FIXES = {
  'San Serif Bold' => 'Sans Serif Bold',
  'Sans Serif Bold Medium Italic' => 'Sans Serif Medium Italic',
  'New Gothic Condensed' => 'News Gothic Condensed',
  'News Gothic Cond' => 'News Gothic Condensed',
  'News Goth Lt Condensed' => 'News Gothic Light Condensed',
  'Gothic Cond X Bd' => 'Gothic Condensed Extra Bold',
  'Garamond light' => 'Garamond',
  'Copper Plate #5' => 'Copper Plate',
  'greek letters' => 'Greek Letters'
}.freeze

INTERNAL_NOTE_PATTERNS = [
  /\Adidn'?t have yet(?: in this size)?\z/i,
  /\Ahad\z/i,
  /\A\d+\s+new\s+out\s+of\s+\d+\z/i,
  /\Aclear hand marking\z/i,
  /\Alooks same as above\z/i,
  /\Asame as above(?: different chars)?\z/i,
  /\Anew in Varityper metal vs\. Hammond\z/i,
  /\Aolder numbering(?:,\s*non-proportional)?\z/i,
  /\ADOUBLE-CHECK NUMBER\z/i,
  /\Aor G 16 60 K\z/i,
  /\A660-8:C\z/i,
  /\A†g\z/i,
  /\A\?\z/
].freeze

def read_sheet_range(spreadsheet_id, range)
  out, err, status = Open3.capture3(
    'gsheets', 'readonly', 'read', spreadsheet_id, range, '--json'
  )
  raise "gsheets CLI failed on #{range}: #{err.strip}" unless status.success?

  rows = JSON.parse(out)
  raise "Empty response for #{range}" if rows.nil? || rows.empty?

  rows
end

def parse_point_number(pt_str)
  s = pt_str.to_s.strip
  return nil if s.empty? || s.include?('?')

  if (m = s.match(/\A(\d+)\s+(\d+)\/(\d+)\z/))
    m[1].to_f + (m[2].to_f / m[3].to_f)
  elsif (m = s.match(/\A(\d+(?:\.\d+)?)\z/))
    m[1].to_f
  end
end

def format_sort_num(val, fallback = 9999.0)
  return fallback if val.nil?

  val.to_f
end

def sync_selectric(audit_notes)
  rows = read_sheet_range(IBM_SPREADSHEET_ID, "'#{IBM_SELECTRIC_TAB}'!A1:P200")
  headers = rows.first.map { |h| h.to_s.strip }

  idx_model = headers.index('For model')
  idx_marking = headers.index('Marking')
  idx_pitch = headers.index('Pitch')
  idx_notes = headers.index('Notes')
  raise 'Missing expected headers in IBM Selectric Catalog tab' unless idx_model && idx_marking && idx_pitch

  raw_items = []
  rows[1..].each_with_index do |r, i|
    next if r.nil? || r.all? { |c| c.to_s.strip.empty? }

    model_raw = r[idx_model].to_s.strip
    marking_raw = r[idx_marking].to_s.strip
    next if model_raw.empty? && marking_raw.empty?

    pitch_raw = r[idx_pitch].to_s.strip
    note_raw = idx_notes ? r[idx_notes].to_s.strip : ''

    compat_key, compat_label = case model_raw
                               when 'I/II' then ['selectric-1-2', 'Selectric I/II (88-char)']
                               when 'III'  then ['selectric-3', 'Selectric III (96-char)']
                               else             ['unknown', 'Unknown']
                               end

    unmarked = marking_raw.empty? || marking_raw == '???'
    marking_display = unmarked ? 'Unmarked' : marking_raw

    pitch_display = pitch_raw.empty? || pitch_raw == '???' ? '—' : pitch_raw
    pitch_group = case pitch_display
                  when '10' then '10 pitch'
                  when '12' then '12 pitch'
                  else 'Special / Other'
                  end

    # Filter out generic condition boilerplate while keeping informative traits
    note_parts = note_raw.split(';').map(&:strip).reject do |part|
      part.empty? || part.casecmp('nice condition').zero?
    end

    audit_notes << "Selectric row #{i + 2}: unmarked element (#{compat_label})" if unmarked

    raw_items << {
      compat_key: compat_key,
      compat_label: compat_label,
      marking: marking_display,
      unmarked: unmarked,
      pitch: pitch_display,
      pitch_group: pitch_group,
      pitch_num: pitch_display[/\A\d+\z/]&.to_i || 999,
      note_parts: note_parts
    }
  end

  grouped = raw_items.group_by { |it| [it[:compat_key], it[:marking].downcase, it[:pitch]] }
  entries = grouped.map do |(_ck, _mk, _pt), list|
    first = list.first
    qty = list.size
    distinct_notes = list.flat_map { |x| x[:note_parts] }.uniq
    notes_str = if distinct_notes.empty?
                  ''
                elsif qty > 1 && list.count { |x| !x[:note_parts].empty? } < qty
                  "Includes #{distinct_notes.join('; ')}"
                else
                  distinct_notes.join('; ')
                end

    {
      'marking' => first[:marking],
      'unmarked' => first[:unmarked],
      'compatibility_key' => first[:compat_key],
      'compatibility' => first[:compat_label],
      'pitch' => first[:pitch],
      'pitch_group' => first[:pitch_group],
      'pitch_sort' => first[:pitch_num],
      'notes' => notes_str,
      'quantity' => qty
    }
  end

  entries.sort_by! do |e|
    [
      e['unmarked'] ? 1 : 0,
      e['compatibility_key'],
      e['marking'].downcase,
      e['pitch_sort']
    ]
  end

  entries
end

def sync_composer(audit_notes)
  rows = read_sheet_range(IBM_SPREADSHEET_ID, "'#{IBM_COMPOSER_TAB}'!A1:M170")
  header_idx = rows.index { |r| r && r[0].to_s.strip == 'Code' }
  raise 'Missing Code header row in Composer tab' unless header_idx

  headers = rows[header_idx].map { |h| h.to_s.strip }
  idx_code = headers.index('Code')
  idx_name = headers.index('Name')
  idx_size = headers.index('Size')
  idx_attr = headers.index('Attributes')
  idx_notes = headers.index('Notes')
  idx_have = headers.index('Have')
  raise 'Missing expected columns in Composer tab' unless idx_code && idx_name && idx_size && idx_attr && idx_have

  by_code = {}
  rows[(header_idx + 1)..].each_with_index do |r, offset|
    row_num = header_idx + 2 + offset
    next if r.nil? || r.all? { |c| c.to_s.strip.empty? }

    code = r[idx_code].to_s.strip
    next if code.empty?
    # Skip summary / formula rows at bottom of sheet
    next if code.start_with?('Total ', 'Distinct ', 'Remaining', 'Never seen')

    have_str = r[idx_have].to_s.strip
    next unless have_str.match?(/\A\d+\z/)

    qty = have_str.to_i
    name = r[idx_name].to_s.strip
    size_str = r[idx_size].to_s.strip
    attr = r[idx_attr].to_s.strip
    notes_raw = idx_notes ? r[idx_notes].to_s.strip : ''

    if name.empty?
      name = if code.start_with?('UN-')
               'Univers'
             elsif code.start_with?('RX-')
               'Unknown / Special'
             else
               'Unknown'
             end
    end

    style_label = if code.start_with?('PRX-') && attr == 'M'
                    'Mathematical'
                  else
                    COMPOSER_STYLE_LABELS[attr] || attr
                  end

    category = if notes_raw.casecmp('Presswire').zero? || code.end_with?(' PW')
                 'Presswire'
               elsif code.start_with?('PRX-', 'RX-') || %w[F G T].include?(attr)
                 'Symbol / Technical'
               else
                 'Standard'
               end

    clean_notes = notes_raw.sub(/\A\?\?\?\s*/i, '').strip
    # Avoid repeating what style_label already says unless informative
    if [style_label.downcase, 'presswire'].include?(clean_notes.downcase)
      clean_notes = ''
    end

    if by_code.key?(code)
      audit_notes << "Composer row #{row_num}: merged duplicate code #{code} (prev Have=#{by_code[code]['quantity']}, +#{qty} => #{by_code[code]['quantity'] + qty})"
      by_code[code]['quantity'] += qty
      by_code[code]['owned'] = by_code[code]['quantity'].positive?
      if by_code[code]['notes'].empty? && !clean_notes.empty?
        by_code[code]['notes'] = clean_notes
      end
    else
      pt_num = parse_point_number(size_str)
      by_code[code] = {
        'code' => code,
        'typeface' => name,
        'point_size' => size_str.empty? ? '—' : size_str,
        'point_sort' => format_sort_num(pt_num),
        'style_code' => attr,
        'style_label' => style_label.empty? ? '—' : style_label,
        'category' => category,
        'notes' => clean_notes,
        'quantity' => qty,
        'owned' => qty.positive?
      }
    end
  end

  style_rank = %w[L M I MI B BI LC MC MIC BC F G T]
  entries = by_code.values.sort_by do |e|
    [
      e['typeface'] == 'Unknown / Special' ? 1 : 0,
      e['typeface'].downcase,
      e['point_sort'],
      style_rank.index(e['style_code']) || 99,
      e['code']
    ]
  end

  entries
end

def infer_shuttle_family(typeface, existing_family)
  fam = existing_family.to_s.strip.downcase
  return 'Sans Serif' if fam == 'sans serif'
  return 'Serif' if fam == 'serif'

  tf = typeface.to_s.downcase
  return 'Other / Symbols' if tf.empty? || tf == '???' || tf.include?('diacritical') || tf.include?('mathematical') || tf.include?('greek')
  return 'Script / Display' if tf.include?('script') || tf.include?('viennese') || tf.include?('fraktur') || tf.include?('monastery') || tf.include?('packard')
  if tf.include?('sans') || tf.include?('gothic') || tf.include?('copper') || tf.include?('univers') || tf.include?('megaron') || tf.include?('park')
    return 'Sans Serif'
  end

  'Serif'
end

def parse_shuttle_marking(norm_raw, style_raw, pt_raw)
  norm = norm_raw.to_s.gsub(/\s+/, ' ').strip
  style = style_raw.to_s.gsub(/\s+/, ' ').strip
  pt = pt_raw.to_s.gsub(/\s+/, ' ').strip

  # Strip triage notes placed in Point Size column on Tim Miller rows
  if pt.match?(/\A(?:NEW!|have\b|\?+\z)/i)
    pt = ''
  end

  lang_prefix = ''
  working = norm.dup

  # Detect language prefix before style number >= 600 (e.g., SP660-10B, FR-675-8C-6, IT-675-10B, I-680-10B, I690-12B, F610-7 1/2 C, S600-10 B, SW660-10B)
  if (lm = working.match(/\A(SP|SW|FR|IT|I|F|S)-?(\d{3,4}\b.*)\z/i))
    lang_prefix = lm[1].upcase
    working = lm[2].strip
  end

  spacing_letter = ''
  extracted_style = ''
  extracted_pt = ''

  if (m = working.match(/\A(\d{3,4})\s*[-:]\s*(\d+(?:\s+\d+\/\d+)?)\s*[-:]?\s*([A-D])?(?:[- ]?[0-9IVX]+)?\z/i))
    extracted_style = m[1]
    extracted_pt = m[2].gsub(/\s+/, ' ')
    spacing_letter = m[3].to_s.upcase
  elsif (m = working.match(/\A0?(\d{2,3}[A-Z]?)\s*[-\s]\s*(\d+(?:\s+\d+\/\d+)?)(?:[-\s]\d+)?\z/i))
    extracted_style = m[1].sub(/\A0+/, '')
    extracted_pt = m[2]
  elsif (m = working.match(/\A(\d{3}\s*#\d+)\z/))
    extracted_style = m[1].gsub(/\s+/, ' ')
  elsif working != '???'
    extracted_style = working.sub(/\A0+/, '')
  end

  final_style = if !style.empty? && style != '???' && !style.include?('-') && !style.start_with?('x')
                  style.sub(/\A0+/, '')
                elsif !extracted_style.empty?
                  extracted_style
                else
                  style == '???' || norm == '???' ? 'Unmarked' : norm
                end

  # Clean e.g. "260-9" in style column -> "260"
  if final_style.match?(/\A\d{3}-\d+\z/) && !extracted_style.empty?
    final_style = extracted_style
  end

  final_pt = !pt.empty? ? pt : extracted_pt
  final_pt = '—' if final_pt.empty? || final_pt == '???'

  [lang_prefix, final_style, final_pt, spacing_letter]
end

def clean_shuttle_notes(notes_raw)
  return '' if notes_raw.to_s.strip.empty?

  parts = notes_raw.split(';').map(&:strip).reject do |p|
    p.empty? || INTERNAL_NOTE_PATTERNS.any? { |re| p.match?(re) }
  end
  parts.join('; ')
end

def sync_shuttles(audit_notes)
  rows = read_sheet_range(SHUTTLES_SPREADSHEET_ID, "'#{SHUTTLES_TAB}'!A1:O320")
  headers = rows.first.map { |h| h.to_s.strip }

  idx_loc = headers.index('Location')
  idx_norm = headers.index('Norm. Marking')
  idx_style = headers.index('Style Number')
  idx_pt = headers.index('Point Size')
  idx_wt = headers.index('Weight/Other')
  idx_fam = headers.index('Family')
  idx_tf = headers.index('Typeface')
  idx_lang = headers.index('Lang')
  idx_notes = headers.index('Notes')
  raise 'Missing expected headers in Shuttles Catalog tab' unless idx_loc && idx_norm && idx_tf

  cur_block = ''
  skipped_blocks = Hash.new(0)
  raw_items = []

  rows[1..].each_with_index do |r, i|
    row_num = i + 2
    next if r.nil? || r.all? { |c| c.to_s.strip.empty? }

    loc = r[idx_loc].to_s.strip
    cur_block = loc unless loc.empty?

    norm_raw = r[idx_norm].to_s.strip
    # Skip section header rows or multi-line research notes with no shuttle marking
    next if norm_raw.empty?

    # Skip unpurchased eBay scratchpad blocks
    if cur_block.start_with?('eBay ') || cur_block.casecmp('NOT BOUGHT').zero?
      skipped_blocks[cur_block] += 1
      next
    end

    style_raw = idx_style ? r[idx_style].to_s.strip : ''
    pt_raw = idx_pt ? r[idx_pt].to_s.strip : ''
    wt_raw = idx_wt ? r[idx_wt].to_s.strip : ''
    fam_raw = idx_fam ? r[idx_fam].to_s.strip : ''
    tf_raw = r[idx_tf].to_s.strip
    lang_raw = idx_lang ? r[idx_lang].to_s.strip : ''
    notes_raw = idx_notes ? r[idx_notes].to_s.strip : ''

    lang_prefix, style_num, pt_display, spacing_letter = parse_shuttle_marking(norm_raw, style_raw, pt_raw)

    is_hammond_black = notes_raw.downcase.include?('hammond-style')
    style_int = style_num[/\A\d+\z/]&.to_i

    system_key, system_label = if is_hammond_black
                                 ['hammond-black', 'Hammond / Early Black']
                               elsif style_int && style_int >= 600
                                 ['varityper-dsj', 'Varityper Proportional (DSJ)']
                               elsif style_int || style_num != 'Unmarked'
                                 ['varityper-fixed', 'Varityper Fixed-Pitch']
                               else
                                 ['varityper-unknown', 'Varityper (Unmarked)']
                               end

    tf_clean = SHUTTLE_TYPEFACE_FIXES[tf_raw] || tf_raw
    tf_clean = 'Unidentified' if tf_clean.empty? || tf_clean == '???'

    lang_clean = lang_raw.gsub('Spanich', 'Spanish').strip
    family_label = infer_shuttle_family(tf_clean, fam_raw)
    notes_clean = clean_shuttle_notes(notes_raw)

    raw_items << {
      row_num: row_num,
      norm_raw: norm_raw.gsub(/\s+/, ' '),
      lang_prefix: lang_prefix,
      style_num: style_num,
      style_int: style_int || 99_999,
      pt_display: pt_display,
      pt_sort: format_sort_num(parse_point_number(pt_display)),
      spacing_letter: spacing_letter,
      system_key: system_key,
      system_label: system_label,
      typeface: tf_clean,
      family: family_label,
      weight: wt_raw,
      language: lang_clean,
      notes: notes_clean
    }
  end

  skipped_blocks.each do |blk, cnt|
    audit_notes << "Shuttles: skipped unowned block '#{blk}' (#{cnt} rows)"
  end

  # Group duplicates by (system_key, lang_prefix, style_num, pt_display, typeface_if_unmarked)
  grouped = raw_items.group_by do |it|
    unmarked_disambig = it[:style_num] == 'Unmarked' ? "#{it[:typeface].downcase}|#{it[:notes].downcase}" : ''
    [it[:system_key], it[:lang_prefix], it[:style_num].downcase, it[:pt_display], unmarked_disambig]
  end

  entries = grouped.map do |_gkey, list|
    # Pick the most complete canonical marking (e.g., 660-8C over 660-8)
    best_spacing = list.map { |x| x[:spacing_letter] }.reject(&:empty?).first.to_s
    distinct_spacings = list.map { |x| x[:spacing_letter] }.reject(&:empty?).uniq
    if distinct_spacings.size > 1
      audit_notes << "Shuttles: multiple spacing letters #{distinct_spacings.inspect} for style #{list.first[:style_num]} #{list.first[:pt_display]} pt"
    end

    first = list.first
    prefix_part = first[:lang_prefix].empty? ? '' : "#{first[:lang_prefix]}-"
    canonical_marking = if first[:style_num] == 'Unmarked'
                          'Unmarked'
                        elsif first[:pt_display] != '—' && !first[:pt_display].include?('?')
                          "#{prefix_part}#{first[:style_num]}-#{first[:pt_display]}#{best_spacing}"
                        else
                          first[:norm_raw]
                        end

    best_tf = list.map { |x| x[:typeface] }.reject { |t| t == 'Unidentified' }.first || 'Unidentified'
    best_fam = list.map { |x| x[:family] }.reject { |f| f == 'Other / Symbols' }.first || first[:family]
    best_lang = list.map { |x| x[:language] }.reject(&:empty?).first.to_s
    notes_list = list.map { |x| x[:notes] }.reject(&:empty?).uniq

    {
      'marking' => canonical_marking,
      'style_number' => first[:style_num],
      'style_sort' => first[:style_int],
      'point_size' => first[:pt_display],
      'point_sort' => first[:pt_sort],
      'typeface' => best_tf,
      'family' => best_fam,
      'system_key' => first[:system_key],
      'system' => first[:system_label],
      'language' => best_lang,
      'notes' => notes_list.join('; '),
      'quantity' => list.size
    }
  end

  system_rank = {
    'hammond-black' => 0,
    'varityper-fixed' => 1,
    'varityper-dsj' => 2,
    'varityper-unknown' => 3
  }

  entries.sort_by! do |e|
    [
      e['style_number'] == 'Unmarked' ? 1 : 0,
      system_rank[e['system_key']] || 9,
      e['style_sort'],
      e['style_number'].downcase,
      e['point_sort'],
      e['marking'].downcase
    ]
  end

  entries
end

audit_mode = false
OptionParser.new do |opts|
  opts.banner = 'Usage: ruby tools/sync-type-elements.rb [--audit]'
  opts.on('--audit', 'Print reconciliation & data-quality audit notes') { audit_mode = true }
end.parse!

audit_notes = []
selectric = sync_selectric(audit_notes)
composer = sync_composer(audit_notes)
shuttles = sync_shuttles(audit_notes)

composer_owned = composer.select { |e| e['owned'] }
composer_missing = composer.reject { |e| e['owned'] }

selectric_total = selectric.sum { |e| e['quantity'] }
composer_owned_total = composer_owned.sum { |e| e['quantity'] }
shuttles_total = shuttles.sum { |e| e['quantity'] }

stats = {
  'grand_total_physical' => selectric_total + composer_owned_total + shuttles_total,
  'grand_total_distinct' => selectric.size + composer_owned.size + shuttles.size,
  'selectric_distinct' => selectric.size,
  'selectric_total' => selectric_total,
  'selectric_1_2_total' => selectric.select { |e| e['compatibility_key'] == 'selectric-1-2' }.sum { |e| e['quantity'] },
  'selectric_3_total' => selectric.select { |e| e['compatibility_key'] == 'selectric-3' }.sum { |e| e['quantity'] },
  'composer_owned_distinct' => composer_owned.size,
  'composer_owned_total' => composer_owned_total,
  'composer_missing_distinct' => composer_missing.size,
  'composer_catalog_distinct' => composer.size,
  'composer_typefaces' => composer.map { |e| e['typeface'] }.reject { |t| t.start_with?('Unknown') }.uniq.sort,
  'composer_sizes' => composer.map { |e| [e['point_sort'], e['point_size']] }.reject { |_, s| s == '—' }.uniq.sort_by(&:first).map(&:last),
  'composer_styles' => composer.map { |e| e['style_label'] }.reject { |s| s == '—' }.uniq.sort,
  'shuttles_distinct' => shuttles.size,
  'shuttles_total' => shuttles_total,
  'shuttles_hammond_total' => shuttles.select { |e| e['system_key'] == 'hammond-black' }.sum { |e| e['quantity'] },
  'shuttles_varityper_total' => shuttles.reject { |e| e['system_key'] == 'hammond-black' }.sum { |e| e['quantity'] },
  'shuttles_families' => shuttles.map { |e| e['family'] }.uniq.sort,
  'shuttles_sizes' => shuttles.map { |e| [e['point_sort'], e['point_size']] }.reject { |_, s| s == '—' || s.include?('?') }.uniq.sort_by(&:first).map(&:last)
}

payload = {
  'stats' => stats,
  'selectric' => selectric,
  'composer' => composer,
  'shuttles' => shuttles
}

header = <<~HDR.chomp
  # Auto-generated by tools/sync-type-elements.rb from Google Sheets:
  #   - IBM Selectric & Composer elements: #{IBM_SPREADSHEET_ID}
  #   - Hammond & Varityper shuttles:      #{SHUTTLES_SPREADSHEET_ID}
  # Do not hand-edit; update the master Google Sheets and re-run `ruby tools/sync-type-elements.rb`.
HDR

FileUtils.mkdir_p(File.dirname(OUT_YML))
yaml_body = YAML.dump(payload, line_width: 110).sub(/\A---\s*\n/, '')
File.write(OUT_YML, "#{header}\n\n#{yaml_body}")

puts "Synced _data/type_elements.yml:"
puts "  - IBM Selectric:          #{selectric.size} distinct (#{selectric_total} physical elements)"
puts "  - IBM Selectric Composer: #{composer_owned.size} distinct owned (#{composer_owned_total} physical elements; #{composer_missing.size} missing in #{composer.size}-code catalog)"
puts "  - Hammond & Varityper:    #{shuttles.size} distinct (#{shuttles_total} physical shuttles)"
puts "  - Grand total owned:      #{stats['grand_total_distinct']} distinct varieties / #{stats['grand_total_physical']} physical elements & shuttles"

if audit_mode && !audit_notes.empty?
  puts "\nAudit notes (#{audit_notes.size}):"
  audit_notes.each { |n| puts "  - #{n}" }
end
