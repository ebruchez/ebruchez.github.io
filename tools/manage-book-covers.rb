#!/usr/bin/env ruby
# frozen_string_literal: true

# Manage local WebP book covers for bruchez.name.
#
# Usage examples:
#   ruby tools/manage-book-covers.rb --status
#   ruby tools/manage-book-covers.rb --status --year 2026
#   ruby tools/manage-book-covers.rb --reading --fetch-online
#   ruby tools/manage-book-covers.rb --fetch-online
#   ruby tools/manage-book-covers.rb --clipboard farmer-le-bateau-fabuleux
#   ruby tools/manage-book-covers.rb --set farmer-le-bateau-fabuleux ~/Downloads/cover.jpg
#   ruby tools/manage-book-covers.rb --inbox

require 'yaml'
require 'json'
require 'uri'
require 'fileutils'
require 'tmpdir'
require 'open3'
require 'optparse'
require 'date'
require 'nokogiri'

ROOT = File.expand_path('..', __dir__)
DATA_DIR = File.join(ROOT, '_data', 'books')
READING_PATH = File.join(ROOT, '_data', 'books_reading.yml')
COVERS_DIR = File.join(ROOT, 'assets', 'pages', 'books', 'covers')
INBOX_DIR = File.join(ROOT, '_covers_inbox')

STOPWORDS = %w[
  le la les un une des du de d l au aux et en dans sur sous pour par avec sans
  the a an of in on at to and or by from tome vol volume book edition
  novel roman history biography autobiography complete
].freeze

PUBLISHER_OG_HOSTS = %w[
  mitpress.mit.edu
  opencircuitsbook.com
  www.opencircuitsbook.com
  typewriterchicago.com
  www.typewriterchicago.com
  www.gallimard.fr
  gallimard.fr
].freeze

def normalize_tokens(str)
  str.to_s
     .gsub(/Æ/i, 'ae')
     .gsub(/Œ/i, 'oe')
     .gsub(/ß/, 'ss')
     .gsub(/Ø/i, 'o')
     .gsub(/Ł/i, 'l')
     .unicode_normalize(:nfd)
     .gsub(/\p{Mn}/, '')
     .downcase
     .scan(/[a-z0-9]+/)
end

def significant_tokens(str)
  normalize_tokens(str).reject { |t| STOPWORDS.include?(t) || t.length < 2 }
end

def load_reading_bundle
  return nil unless File.exist?(READING_PATH)

  entries = YAML.safe_load(File.read(READING_PATH), permitted_classes: [Date]) || []
  ['reading', READING_PATH, entries]
end

def load_all_bundles(filter_year = nil)
  if filter_year.to_s == 'reading'
    b = load_reading_bundle
    return b ? [b] : []
  end

  paths = Dir.glob(File.join(DATA_DIR, '*.yml')).sort.reverse
  paths.select! { |p| File.basename(p, '.yml') == filter_year.to_s } if filter_year
  list = paths.map do |p|
    yr = File.basename(p, '.yml')
    entries = YAML.safe_load(File.read(p), permitted_classes: [Date]) || []
    [yr, p, entries]
  end

  if filter_year.nil? && (b = load_reading_bundle)
    list.unshift(b)
  end
  list
end

def save_bundle_yaml(label, path, entries)
  yaml_str = YAML.dump(entries, line_width: 100).sub(/\A---\s*\n/, '')
  header = label == 'reading' ? '# Books currently being read, shown at the top of /pages/books/' : "# Book reads for #{label}"
  File.write(path, "#{header}\n#{yaml_str}")
  books_page = File.join(ROOT, 'pages', 'books.md')
  FileUtils.touch(books_page) if File.exist?(books_page)
end

def find_entry(entry_id)
  load_all_bundles.each do |label, path, entries|
    idx = entries.index { |e| e['id'] == entry_id }
    return [label, path, entries, entries[idx]] if idx
  end
  nil
end

def magick_binary
  @magick_binary ||= ['/opt/homebrew/bin/magick', '/usr/local/bin/magick', 'magick'].find do |bin|
    system('which', bin, out: File::NULL, err: File::NULL) || File.executable?(bin)
  end
end

def image_pixel_dimensions(path)
  bin = magick_binary
  return nil unless bin

  out, _err, status = Open3.capture3(bin, 'identify', '-format', '%w %h', "#{path}[0]")
  return nil unless status.success?

  w, h = out.strip.split.map(&:to_i)
  w.positive? && h.positive? ? [w, h] : nil
rescue StandardError
  nil
end

def convert_to_webp(src_path, dest_path, enforce_min_size: false)
  bin = magick_binary
  raise 'ImageMagick (magick) not found in PATH' unless bin

  if enforce_min_size
    dims = image_pixel_dimensions(src_path)
    return false unless dims

    w, h = dims
    return false if w < 140 || h < 180
    # Skip overly wide banner/hero graphics (e.g. non-cover og:images)
    return false if w.to_f / h.to_f > 1.35
  end

  FileUtils.mkdir_p(File.dirname(dest_path))
  cmd = [
    bin, "#{src_path}[0]",
    '-auto-orient',
    '-resize', '500x780>',
    '-strip',
    '-quality', '82',
    dest_path
  ]
  _out, err, status = Open3.capture3(*cmd)
  raise "ImageMagick failed: #{err}" unless status.success? && File.exist?(dest_path)

  true
end

ResultHTTP = Struct.new(:code, :body, :content_type)

def http_get(url_str, timeout: 12)
  out, _err, status = Open3.capture3(
    'curl', '-sSL',
    '--max-time', timeout.to_s,
    '-A', 'BruchezNameBookCovers/1.0 (https://blog.bruchez.name; mailto:erik@bruchez.org)',
    '-w', "\n__META__:%{http_code}:%{content_type}",
    url_str
  )
  return nil unless status.success? && out.include?("\n__META__:")

  body, meta = out.rpartition("\n__META__:").values_at(0, 2)
  code, ctype = meta.to_s.strip.split(':', 2)
  return nil unless code == '200' && body.bytesize.positive?

  ResultHTTP.new(code, body, ctype.to_s)
rescue StandardError
  nil
end

def download_and_convert_image(img_url, dest_webp, enforce_min_size: true)
  res = http_get(img_url)
  return false unless res && res.body && res.body.bytesize > 2500

  ctype = res.content_type.to_s.downcase
  return false if ctype.include?('text/html') || ctype.include?('image/gif')

  Dir.mktmpdir('book-cover-') do |dir|
    ext = case ctype
          when /png/  then '.png'
          when /webp/ then '.webp'
          else '.jpg'
          end
    tmp_src = File.join(dir, "raw#{ext}")
    File.binwrite(tmp_src, res.body)
    return convert_to_webp(tmp_src, dest_webp, enforce_min_size: enforce_min_size)
  end
rescue StandardError => e
  warn "  ! Failed converting #{img_url}: #{e.message}"
  false
end

def extract_isbn10_from_url(url)
  return nil if url.nil? || url.to_s.empty?

  # Amazon /dp/XXXXXXXXXX where X is ISBN-10 (not ASIN starting with B0)
  if (m = url.to_s.match(%r{/(?:dp|product)/([0-9]{9}[0-9X])(?:/|\?|\z)}i))
    return m[1].upcase
  end
  nil
end

def fetch_publisher_og_image(entry)
  url = entry['url'].to_s.strip
  return nil if url.empty?

  uri = URI.parse(url)
  return nil unless PUBLISHER_OG_HOSTS.include?(uri.host&.downcase)

  res = http_get(url)
  return nil unless res

  doc = Nokogiri::HTML(res.body)
  og = doc.at_css('meta[property="og:image"]')&.[]('content') ||
       doc.at_css('meta[name="twitter:image"]')&.[]('content')
  return nil if og.nil? || og.strip.empty?

  og = og.strip.sub(%r{\A//}, 'https://').sub(%r{\Ahttp://}, 'https://')
  URI.join(url, og).to_s
rescue StandardError
  nil
end

def clean_search_title(title)
  title.to_s
       .gsub(/\s*\([^)]*Tripods[^)]*\)/i, '')
       .gsub(/\s*\(A Culture Novel[^)]*\)/i, '')
       .gsub(/\s*\(Schachnovelle\)/i, '')
       .gsub(/,\s*Tome\s+[IVX0-9]+/i, '')
       .gsub(/\s*[—–-]\s+/, ' ')
       .gsub(/[^\p{L}\p{N}\s'-]/, ' ')
       .gsub(/\s+/, ' ')
       .strip
end

def candidate_matches_entry?(entry, cand_title, cand_author)
  entry_title = clean_search_title(entry['title'])
  return false if entry_title.empty?

  # Skip study guides / summaries / box sets
  if cand_title.to_s.match?(/\b(summary|study guide|cliff ?notes|sparknotes|résumé|fiche de lecture|analyse complète|box set|boxed set|collection|omnibus|trilogy|trilogie)\b/i) &&
     !entry['title'].to_s.match?(/complete|collection|tales/i)
    return false
  end

  title_tokens = significant_tokens(entry_title)
  title_tokens = normalize_tokens(entry_title) if title_tokens.empty?
  cand_title_tokens = normalize_tokens(cand_title)
  cand_all_tokens = normalize_tokens("#{cand_title} #{cand_author}")

  return false if title_tokens.empty?

  matched_title = title_tokens.count { |t| cand_title_tokens.include?(t) }
  ratio = matched_title.to_f / title_tokens.size
  return false if ratio < 0.7

  authors = Array(entry['authors'])
  unless authors.empty?
    surnames = authors.map { |a| normalize_tokens(a).last }.compact.uniq
    return false unless surnames.any? { |s| cand_all_tokens.include?(s) }
  end

  true
end

def search_apple_books_cover(entry)
  country = entry['language'].to_s.downcase == 'french' ? 'fr' : 'us'
  title_q = clean_search_title(entry['title'])
  author_surname = Array(entry['authors']).first.to_s.split.last.to_s
  q = author_surname.empty? ? title_q : "#{title_q} #{author_surname}"

  url = "https://itunes.apple.com/search?media=ebook&entity=ebook&country=#{country}&limit=8&term=#{URI.encode_www_form_component(q)}"
  res = http_get(url)
  return nil unless res

  results = JSON.parse(res.body)['results'] || []
  results.each do |r|
    next unless candidate_matches_entry?(entry, r['trackName'], r['artistName'])

    art = r['artworkUrl100'].to_s
    next if art.empty?

    hi = art.sub(%r{/100x100bb\.(jpg|png)\z}i, '/600x600bb.\1')
    return [hi, "Apple(#{country}): #{r['trackName']} (#{r['artistName']})"]
  end
  nil
rescue StandardError
  nil
end

def search_open_library_cover(entry)
  title_q = clean_search_title(entry['title'])
  author_q = Array(entry['authors']).first.to_s
  params = ["title=#{URI.encode_www_form_component(title_q)}"]
  params << "author=#{URI.encode_www_form_component(author_q)}" unless author_q.empty?
  params << 'limit=6'
  params << 'fields=title,author_name,cover_i,language'

  url = "https://openlibrary.org/search.json?#{params.join('&')}"
  res = http_get(url)
  return nil unless res

  docs = JSON.parse(res.body)['docs'] || []
  docs.each do |d|
    next unless d['cover_i']

    authors_str = Array(d['author_name']).join(', ')
    next unless candidate_matches_entry?(entry, d['title'], authors_str)

    return ["https://covers.openlibrary.org/b/id/#{d['cover_i']}-L.jpg?default=false", "OpenLibrary: #{d['title']} (#{authors_str})"]
  end
  nil
rescue StandardError
  nil
end

def print_status(filter_year)
  total = 0
  total_cov = 0
  load_all_bundles(filter_year).each do |label, _path, entries|
    with_cover = entries.count { |e| e['cover'] && File.exist?(File.join(COVERS_DIR, File.basename(e['cover']))) }
    with_rev = entries.count { |e| e['review'] }
    total += entries.size
    total_cov += with_cover
    puts format('=== %-8s: %2d entries | %2d covers | %2d with notes ===', label, entries.size, with_cover, with_rev)
    next unless filter_year

    entries.each do |e|
      cov = e['cover'] && File.exist?(File.join(COVERS_DIR, File.basename(e['cover']))) ? '[COVER]' : '[     ]'
      rev = e['review'] ? '[NOTE]' : '[    ]'
      puts format('  %s %s %-44s %s', cov, rev, e['id'][0, 44], e['title'])
    end
  end
  puts "Total: #{total_cov}/#{total} covers" unless filter_year
end

def process_inbox
  FileUtils.mkdir_p(INBOX_DIR)
  files = Dir.glob(File.join(INBOX_DIR, '*.{jpg,jpeg,png,webp,heic,tif,tiff}'), File::FNM_CASEFOLD)
  if files.empty?
    puts "No images found in #{INBOX_DIR}. Drop <entry-id>.jpg/.png files there and re-run --inbox."
    return
  end

  processed_dir = File.join(INBOX_DIR, 'processed')
  FileUtils.mkdir_p(processed_dir)

  files.each do |src|
    id = File.basename(src, File.extname(src))
    found = find_entry(id)
    unless found
      warn "  ! No book YAML entry found with id '#{id}' (skipping #{File.basename(src)})"
      next
    end

    label, yml_path, entries, entry = found
    dest_name = "#{id}.webp"
    dest_path = File.join(COVERS_DIR, dest_name)
    convert_to_webp(src, dest_path, enforce_min_size: false)
    entry['cover'] = dest_name
    save_bundle_yaml(label, yml_path, entries)
    FileUtils.mv(src, File.join(processed_dir, File.basename(src)))
    puts "  + Saved #{dest_name} (#{(File.size(dest_path) / 1024.0).round(1)} KB) -> #{label}"
  end
end

def set_cover_for_id(entry_id, source)
  found = find_entry(entry_id)
  abort "Error: No book entry found with id '#{entry_id}'" unless found

  label, yml_path, entries, entry = found
  dest_name = "#{entry_id}.webp"
  dest_path = File.join(COVERS_DIR, dest_name)

  if source.match?(%r{\Ahttps?://}i)
    ok = download_and_convert_image(source, dest_path, enforce_min_size: false)
    abort "Error: Could not download or convert image from #{source}" unless ok
  else
    expanded = File.expand_path(source)
    abort "Error: File does not exist: #{expanded}" unless File.exist?(expanded)
    convert_to_webp(expanded, dest_path, enforce_min_size: false)
  end

  entry['cover'] = dest_name
  save_bundle_yaml(label, yml_path, entries)
  puts "Updated #{entry['title']} (#{label}) -> #{dest_name} (#{(File.size(dest_path) / 1024.0).round(1)} KB)"
end

def set_cover_from_clipboard(entry_id)
  found = find_entry(entry_id)
  abort "Error: No book entry found with id '#{entry_id}'" unless found

  label, yml_path, entries, entry = found
  dest_name = "#{entry_id}.webp"
  dest_path = File.join(COVERS_DIR, dest_name)

  Dir.mktmpdir('clipboard-cover-') do |dir|
    png_path = File.join(dir, 'clipboard.png')
    applescript = <<~APPLESCRIPT
      try
        set imgData to the clipboard as «class PNGf»
        set outFile to open for access POSIX file "#{png_path}" with write permission
        set eof outFile to 0
        write imgData to outFile
        close access outFile
      on error errMsg
        error errMsg
      end try
    APPLESCRIPT
    _out, err, status = Open3.capture3('osascript', '-e', applescript)
    abort "Error reading image from macOS clipboard: #{err.strip}" unless status.success? && File.exist?(png_path)

    convert_to_webp(png_path, dest_path, enforce_min_size: false)
  end

  entry['cover'] = dest_name
  save_bundle_yaml(label, yml_path, entries)
  puts "Saved clipboard cover for #{entry['title']} (#{label}) -> #{dest_name} (#{(File.size(dest_path) / 1024.0).round(1)} KB)"
end

def fetch_online(filter_year, limit: nil)
  fetched = 0
  missed = []

  load_all_bundles(filter_year).each do |label, yml_path, entries|
    dirty = false
    entries.each do |entry|
      break if limit && fetched >= limit
      if entry['cover'] && File.exist?(File.join(COVERS_DIR, File.basename(entry['cover'])))
        next
      end
      # Skip non-book rollup entry
      next if entry['id'] == 'doyle-more-sherlock-holmes-stories'

      dest_name = "#{entry['id']}.webp"
      dest_path = File.join(COVERS_DIR, dest_name)
      saved = false

      # 1. Open publisher og:image
      if !saved && (og_url = fetch_publisher_og_image(entry))
        if download_and_convert_image(og_url, dest_path, enforce_min_size: true)
          puts "  [OG]     #{label} #{entry['title']} -> #{dest_name} (#{(File.size(dest_path) / 1024.0).round(1)} KB)"
          saved = true
        end
      end

      # 2. Direct Open Library ISBN-10 cover if URL contains an ISBN
      if !saved && (isbn = extract_isbn10_from_url(entry['url']))
        ol_url = "https://covers.openlibrary.org/b/isbn/#{isbn}-L.jpg?default=false"
        if download_and_convert_image(ol_url, dest_path, enforce_min_size: true)
          puts "  [ISBN]   #{label} #{entry['title']} (#{isbn}) -> #{dest_name} (#{(File.size(dest_path) / 1024.0).round(1)} KB)"
          saved = true
        end
      end

      # 3. Apple Books Search API (language-aware storefront)
      if !saved && (hit = search_apple_books_cover(entry))
        art_url, matched_label = hit
        if download_and_convert_image(art_url, dest_path, enforce_min_size: true)
          puts "  [APPLE]  #{label} #{entry['title']} <= #{matched_label} (#{(File.size(dest_path) / 1024.0).round(1)} KB)"
          saved = true
        end
      end

      # 4. Open Library Search API fallback
      if !saved && (hit = search_open_library_cover(entry))
        art_url, matched_label = hit
        if download_and_convert_image(art_url, dest_path, enforce_min_size: true)
          puts "  [OL]     #{label} #{entry['title']} <= #{matched_label} (#{(File.size(dest_path) / 1024.0).round(1)} KB)"
          saved = true
        end
      end

      if saved
        entry['cover'] = dest_name
        dirty = true
        fetched += 1
      else
        missed << "#{label}: #{entry['id']} (#{entry['title']})"
      end

      sleep 0.25
    end
    save_bundle_yaml(label, yml_path, entries) if dirty
  end

  puts "Done. Fetched #{fetched} new cover(s)."
  unless missed.empty?
    puts "Missed (#{missed.size}):"
    missed.each { |m| puts "  - #{m}" }
  end
end

options = {}
parser = OptionParser.new do |opts|
  opts.banner = 'Usage: ruby tools/manage-book-covers.rb [options]'
  opts.on('--status', 'Show cover and notes status summary') { options[:mode] = :status }
  opts.on('--year YEAR', 'Filter to a specific year (e.g. 2026)') { |y| options[:year] = y }
  opts.on('--reading', 'Target _data/books_reading.yml') { options[:year] = 'reading' }
  opts.on('--inbox', 'Ingest dropped images from _covers_inbox/<id>.*') { options[:mode] = :inbox }
  opts.on('--clipboard ID', 'Save cover from macOS clipboard for entry ID') do |id|
    options[:mode] = :clipboard
    options[:id] = id
  end
  opts.on('--set ID', 'Set cover for ID (pass file path or image URL as next arg)') do |id|
    options[:mode] = :set
    options[:id] = id
  end
  opts.on('--fetch-online', 'Fetch high-confidence covers from publisher pages, Open Library & Apple Books') do
    options[:mode] = :fetch_online
  end
  opts.on('--limit N', Integer, 'Max covers to fetch in one run') { |n| options[:limit] = n }
end
parser.parse!(ARGV)

case options[:mode]
when :inbox
  process_inbox
when :clipboard
  set_cover_from_clipboard(options[:id])
when :set
  src = ARGV.shift || abort('Error: Provide a file path or image URL after --set <id>')
  set_cover_for_id(options[:id], src)
when :fetch_online
  fetch_online(options[:year], limit: options[:limit])
else
  print_status(options[:year])
end
