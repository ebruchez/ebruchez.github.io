# frozen_string_literal: true

require 'date'
require 'uri'

module BruchezBooksData
  MONTH_ABBR = %w[nil Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec].freeze
  COVERS_REL_DIR = '/assets/pages/books/covers'

  FilterHost = Class.new do
    include Liquid::StandardFilters
  end.new

  module_function

  # Fast pure-Ruby WebP / PNG header dimension reader (prevents CLS without spawning processes)
  def image_dimensions(abs_path)
    return nil unless abs_path && File.exist?(abs_path)

    header = File.binread(abs_path, 64)
    return nil if header.nil? || header.bytesize < 24

    if header.byteslice(0, 4) == 'RIFF' && header.byteslice(8, 4) == 'WEBP'
      chunk = header.byteslice(12, 4)
      case chunk
      when 'VP8 '
        return nil if header.bytesize < 30
        w = header.byteslice(26, 2).unpack1('v') & 0x3fff
        h = header.byteslice(28, 2).unpack1('v') & 0x3fff
        return [w, h] if w.positive? && h.positive?
      when 'VP8L'
        return nil if header.bytesize < 25
        bits = header.byteslice(21, 4).unpack1('V')
        w = (bits & 0x3fff) + 1
        h = ((bits >> 14) & 0x3fff) + 1
        return [w, h] if w.positive? && h.positive?
      when 'VP8X'
        return nil if header.bytesize < 30
        b = header.byteslice(24, 6).bytes
        w = (b[0] | (b[1] << 8) | (b[2] << 16)) + 1
        h = (b[3] | (b[4] << 8) | (b[5] << 16)) + 1
        return [w, h] if w.positive? && h.positive?
      end
    elsif header.byteslice(0, 8) == "\x89PNG\r\n\x1a\n".b
      w, h = header.byteslice(16, 8).unpack('NN')
      return [w, h] if w.positive? && h.positive?
    end
    nil
  rescue StandardError
    nil
  end

  def format_read_date(raw)
    return nil if raw.nil?

    s = raw.to_s.strip
    return nil if s.empty?

    if (m = s.match(/\A(\d{4})-(\d{2})\s+to\s+(\d{4})-(\d{2})\z/i))
      m1 = m[2].to_i
      m2 = m[4].to_i
      if m1.between?(1, 12) && m2.between?(1, 12)
        return m[1] == m[3] ? "#{MONTH_ABBR[m1]}–#{MONTH_ABBR[m2]} #{m[1]}" : "#{MONTH_ABBR[m1]} #{m[1]} – #{MONTH_ABBR[m2]} #{m[3]}"
      end
    elsif (m = s.match(/\A(\d{4})-(\d{2})-(\d{2})\z/))
      yr = m[1].to_i
      mo = m[2].to_i
      dy = m[3].to_i
      return "#{MONTH_ABBR[mo]} #{dy}, #{yr}" if mo.between?(1, 12)
    elsif (m = s.match(/\A(\d{4})-(\d{2})(?:-(?:xx|2x|0x)|\?)?\z/i))
      yr = m[1].to_i
      mo = m[2].to_i
      return "#{MONTH_ABBR[mo]} #{yr}" if mo.between?(1, 12)
    elsif (m = s.match(/\A(\d{4})-0x\z/i))
      return m[1]
    end
    s
  end

  def external_url_label(url)
    return nil if url.nil? || url.to_s.strip.empty?

    host = URI.parse(url.to_s.strip).host.to_s.downcase.sub(/\Awww\./, '')
    case host
    when /wikipedia\.org/        then 'Wikipedia'
    when /goodreads\.com/        then 'Goodreads'
    when /amazon\./              then 'Amazon'
    when /mitpress\.mit\.edu/    then 'MIT Press'
    when /opencircuitsbook\.com/ then 'Open Circuits'
    when /typewriterchicago\.com/ then 'Typewriter Chicago'
    when /typewritermuseum\.org/ then 'Typewriter Museum'
    when /gallimard\.fr/         then 'Gallimard'
    when /worldcat\.org/         then 'WorldCat'
    else
      host.empty? ? 'Reference' : host
    end
  rescue StandardError
    'Reference'
  end

  def format_authors(list)
    arr = Array(list).map(&:to_s).map(&:strip).reject(&:empty?)
    return nil if arr.empty?
    return arr.first if arr.size == 1
    return "#{arr[0]} & #{arr[1]}" if arr.size == 2

    arr.join(', ')
  end

  def normalize_search(str)
    str.to_s
       .gsub(/Æ/i, 'ae')
       .gsub(/Œ/i, 'oe')
       .gsub(/ß/, 'ss')
       .gsub(/Ø/i, 'o')
       .gsub(/Ł/i, 'l')
       .unicode_normalize(:nfd)
       .gsub(/\p{Mn}/, '')
       .downcase
       .gsub(/\s+/, ' ')
       .strip
  end

  def enrich_item!(item, converter, site_source, year_log = nil)
    item['year_log'] = year_log if year_log
    item['read_date_display'] = format_read_date(item['read_date'])
    item['authors_display'] = format_authors(item['authors'])
    item['url_label'] = external_url_label(item['url']) if item['url']

    case item['format'].to_s.downcase
    when 'audiobook'
      item['format_label'] = 'Audiobook'
      item['format_icon'] = 'fas fa-headphones'
    when 'ebook'
      item['format_label'] = 'Ebook'
      item['format_icon'] = 'fas fa-tablet-alt'
    when 'paper'
      item['format_label'] = 'Paper'
      item['format_icon'] = 'fas fa-book'
    end

    if (cov = item['cover'].to_s.strip) && !cov.empty?
      rel_url = cov.start_with?('/') ? cov : "#{COVERS_REL_DIR}/#{cov}"
      abs_cov = File.join(site_source, rel_url.delete_prefix('/'))
      if File.exist?(abs_cov)
        item['cover_url'] = rel_url
        dims = image_dimensions(abs_cov)
        if dims
          item['cover_width'] = dims[0]
          item['cover_height'] = dims[1]
        else
          item['cover_width'] = 400
          item['cover_height'] = 600
        end
      end
    end

    review_plain = ''
    if (rev = item['review'].to_s.strip) && !rev.empty?
      item['review_html'] = converter.convert(rev)
      review_plain = FilterHost.strip_html(item['review_html']).gsub(/\s+/, ' ').strip
    end

    spoilers_plain = ''
    if (sp = item['spoilers'].to_s.strip) && !sp.empty?
      item['spoilers_html'] = converter.convert(sp)
      spoilers_plain = FilterHost.strip_html(item['spoilers_html']).gsub(/\s+/, ' ').strip
    end

    if item['rating']
      r = item['rating'].to_f
      full = r.floor
      empty = [5 - full, 0].max
      item['rating_stars_full'] = full
      item['rating_stars_empty'] = empty
      item['rating_display'] = (r == r.to_i ? r.to_i.to_s : r.to_s)
    end

    item['has_notes'] = !!(item['review_html'] || item['spoilers_html'])
    item['is_compact'] = !item['cover_url'] && !item['has_notes']

    search_parts = [
      item['title'],
      item['subtitle'],
      item['authors_display'],
      item['editor'],
      item['publisher'],
      item['narrator'],
      item['edition'],
      item['year'],
      item['year_log'],
      item['language'],
      item['format'],
      review_plain[0, 500],
      spoilers_plain[0, 200]
    ].compact.map(&:to_s)
    item['search_text'] = normalize_search(search_parts.join(' '))
  end

  def enrich_all(site)
    converter = site.find_converter_instance(Jekyll::Converters::Markdown)

    reading_list = Array(site.data['books_reading'])
    reading_list.each do |item|
      enrich_item!(item, converter, site.source, nil)
    end
    site.data['books_reading_enriched'] = reading_list

    books_hash = site.data['books']
    return unless books_hash.is_a?(Hash) && !books_hash.empty?

    years_sorted = books_hash.keys.grep(/\A\d{4}\z/).sort.reverse

    years_meta = []
    total_read = 0
    total_reviewed = 0
    total_rated = 0
    total_rereads = 0
    lang_counts = Hash.new(0)
    format_counts = Hash.new(0)

    years_sorted.each do |yr|
      entries = Array(books_hash[yr])
      entries.each do |entry|
        enrich_item!(entry, converter, site.source, yr)
        total_read += 1
        total_reviewed += 1 if entry['has_notes']
        total_rated += 1 if entry['rating']
        total_rereads += 1 if entry['reread']
        lang_counts[entry['language']] += 1 if entry['language'] && !entry['language'].empty?
        format_counts[entry['format'].downcase] += 1 if entry['format'] && !entry['format'].empty?
      end

      years_meta << {
        'year' => yr,
        'count' => entries.size,
        'reviewed_count' => entries.count { |e| e['has_notes'] },
        'rated_count' => entries.count { |e| e['rating'] },
        'entries' => entries
      }
    end

    site.data['books_years'] = years_meta
    site.data['books_stats'] = {
      'total_read' => total_read,
      'total_reviewed' => total_reviewed,
      'total_rated' => total_rated,
      'total_rereads' => total_rereads,
      'reading_count' => reading_list.size,
      'first_year' => years_sorted.last,
      'latest_year' => years_sorted.first,
      'french_count' => lang_counts['French'],
      'english_count' => lang_counts['English'],
      'audiobook_count' => format_counts['audiobook'],
      'paper_count' => format_counts['paper'],
      'ebook_count' => format_counts['ebook']
    }
  end

  def register_incremental_dependencies(site)
    regen = site.respond_to?(:regenerator) ? site.regenerator : nil
    return if regen.nil? || regen.disabled?

    data_deps = Dir.glob(site.in_source_dir('_data/books/*.yml'))
    reading_yml = site.in_source_dir('_data/books_reading.yml')
    data_deps << reading_yml if File.exist?(reading_yml)

    site.pages.each do |page|
      next unless page.data['layout'].to_s == 'books'

      page_path = site.in_source_dir(page.relative_path)
      data_deps.each { |dep| regen.add_dependency(page_path, dep) }

      all_entries = Array(site.data['books_reading_enriched']) +
                    Array(site.data['books_years']).flat_map { |ym| Array(ym['entries']) }
      all_entries.each do |entry|
        next unless entry['cover_url']

        cov_abs = site.in_source_dir(entry['cover_url'].delete_prefix('/'))
        regen.add_dependency(page_path, cov_abs) if File.exist?(cov_abs)
      end
    end
  end
end

Jekyll::Hooks.register :site, :pre_render do |site|
  BruchezBooksData.enrich_all(site)
  BruchezBooksData.register_incremental_dependencies(site)
end

Jekyll::Hooks.register :site, :post_render do |site|
  BruchezBooksData.register_incremental_dependencies(site)
end
