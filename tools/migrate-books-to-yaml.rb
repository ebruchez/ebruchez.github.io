#!/usr/bin/env ruby
# frozen_string_literal: true

# One-time migration tool: converts `/Users/ebruchez/Projects/Public on github/Books.md`
# into structured YAML files under `_data/books/<year>.yml` and `_data/books_reading.yml`.
#
# Do NOT re-run after editing `_data/books/*.yml` by hand.

require 'yaml'
require 'fileutils'

SOURCE_PATH = ARGV[0] || '/Users/ebruchez/Projects/Public on github/Books.md'
ROOT = File.expand_path('..', __dir__)
BOOKS_DATA_DIR = File.join(ROOT, '_data', 'books')
READING_DATA_PATH = File.join(ROOT, '_data', 'books_reading.yml')

abort "Source file not found: #{SOURCE_PATH}" unless File.exist?(SOURCE_PATH)

def slugify(str)
  s = str.to_s
         .gsub(/Æ/i, 'ae')
         .gsub(/Œ/i, 'oe')
         .gsub(/ß/, 'ss')
         .gsub(/Ø/i, 'o')
         .gsub(/Ł/i, 'l')
         .unicode_normalize(:nfd)
         .gsub(/\p{Mn}/, '')
         .downcase
         .gsub(/[^a-z0-9]+/, '-')
         .gsub(/\A-+|-+\z/, '')
  s[0, 64].sub(/-+\z/, '')
end

# Known multi-hyphen titles or missing-author overrides from Books.md
SPECIAL_SPLIT = {
  'Benoît Mouchart - Michel Greg - dialogues sans bulles' => [['Benoît Mouchart'], 'Michel Greg — Dialogues sans bulles'],
  "Blaise Cendrars - L'or - La Merveilleuse Histoire du général Johann August Suter" => [['Blaise Cendrars'], "L'Or — La Merveilleuse Histoire du général Johann August Suter"],
  'Geoffrey D. Austrian - Herman Hollerith - Forgotten giant of information processing' => [['Geoffrey D. Austrian'], 'Herman Hollerith: Forgotten Giant of Information Processing'],
  'Thomas S. Mullaney - The Chinese Typewriter - A History' => [['Thomas S. Mullaney'], 'The Chinese Typewriter: A History'],
  'Notre-Dame de Paris - Neuf siècles d\'histoire' => [[], "Notre-Dame de Paris — Neuf siècles d'histoire"],
  "Neil Gaiman and Charles Vess' Stardust" => [['Neil Gaiman', 'Charles Vess'], 'Stardust'],
  'The Typewriter Legend' => [[], 'The Typewriter Legend'],
  'Einstein: His Life and Universe' => [['Walter Isaacson'], 'Einstein: His Life and Universe'],
  'Miles - The Autobiography' => [['Miles Davis', 'Quincy Troupe'], 'Miles: The Autobiography'],
  'A Game of Thrones: A Song of Ice and Fire, Book 1' => [['George R. R. Martin'], 'A Game of Thrones'],
  'Good Omens: The Nice and Accurate Prophecies of Agnes Nutter, Witch' => [['Terry Pratchett', 'Neil Gaiman'], 'Good Omens'],
  'Bright from the Start' => [['Jill Stamm', 'Paula Spencer'], 'Bright from the Start'],
  'The Selfish Gene' => [['Richard Dawkins'], 'The Selfish Gene'],
  'more Sherlock Holmes stories.' => [['Arthur Conan Doyle'], 'More Sherlock Holmes stories']
}.freeze

TYPO_FIXES = {
  'Cinq semaine en ballon' => 'Cinq semaines en ballon',
  'Pars vite et revient tard' => 'Pars vite et reviens tard',
  'The Dark Forrest' => 'The Dark Forest',
  'Bob Woodard' => 'Bob Woodward',
  'Thomas Payne' => 'Thomas Paine',
  'Richard Feynmann' => 'Richard Feynman',
  "Surely you're joking, Mr. Feynmann" => "Surely You're Joking, Mr. Feynman!",
  "All the president's men" => "All the President's Men",
  'The storm before the storm' => 'The Storm Before the Storm',
  'The eyes of the overworld' => 'The Eyes of the Overworld',
  'Les trois mousquetaires' => 'Les Trois Mousquetaires',
  "L'étranger" => "L'Étranger",
  'The typewriter and the men who made it' => 'The Typewriter and the Men Who Made It',
  'Les misérables, Tome I' => 'Les Misérables, Tome I',
  'Les misérables, Tome II' => 'Les Misérables, Tome II'
}.freeze

def apply_typo_fixes(str)
  out = str.to_s.dup
  TYPO_FIXES.each { |k, v| out.gsub!(k, v) }
  out
end

def split_authors_and_title(raw_label)
  clean = raw_label.to_s.strip.gsub(/\s+/, ' ')
  # Extract trailing (YYYY) or (YYYY-YYYY) publication year if present
  pub_year = nil
  if (m = clean.match(/\s*\((\d{4}(?:-\d{4})?)\)\z/))
    pub_year = m[1].include?('-') ? m[1] : m[1].to_i
    clean = clean[0...m.begin(0)].strip
  end

  # Remove trailing italic note like *(part of The Belgariad)*
  edition_note = nil
  if (m = clean.match(/\s*\*\(([^)]+)\)\*\z/))
    edition_note = m[1].strip
    clean = clean[0...m.begin(0)].strip
  end

  if SPECIAL_SPLIT.key?(clean)
    authors, title = SPECIAL_SPLIT[clean]
    return [authors.dup, apply_typo_fixes(title), pub_year, edition_note]
  end

  if clean.include?(' - ')
    author_part, title_part = clean.split(' - ', 2).map(&:strip)
    author_part = apply_typo_fixes(author_part)
    title_part = apply_typo_fixes(title_part)
    authors = if author_part.include?(' and ')
                author_part.split(/\s+and\s+/).map(&:strip)
              elsif author_part.include?(',') && !author_part.match?(/,\s*(?:Jr\.?|Sr\.?|III?)\z/i)
                author_part.split(',').map(&:strip)
              else
                [author_part]
              end
    [authors, title_part, pub_year, edition_note]
  else
    [[], apply_typo_fixes(clean), pub_year, edition_note]
  end
end

def parse_tags(tag_str)
  tags = tag_str.to_s.scan(/#([a-z0-9_?+-]+)/i).flatten.map { |t| t.downcase.delete('?') }
  info = {}
  info[:reread] = true if tags.include?('reread')
  if tags.include?('audiobook')
    info[:format] = 'audiobook'
  elsif tags.include?('ebook')
    info[:format] = 'ebook'
  elsif tags.include?('paper')
    info[:format] = 'paper'
  end
  info[:language] = 'French' if tags.include?('french')
  info[:source_tag] = 'Project Gutenberg' if tags.include?('gutenberg')
  info
end

def clean_note_text(text)
  text.to_s.rstrip.gsub('[]period of depression (1870s)]', '[period of depression (1870s)]')
end

def render_bullet_lines(lines)
  # Filter out TODO and local Reading/ highlight links
  filtered = lines.reject do |ln|
    stripped = ln.strip.sub(/\A-\s*/, '')
    stripped.match?(/\ATODO\z/i) || stripped.match?(/\A\[highlights[^\]]*\]\(Reading\//i)
  end
  return nil if filtered.empty?

  # Determine minimum indentation to normalize while preserving nested bullet hierarchy
  indents = filtered.map { |l| l[/\A */].length }
  min_indent = indents.min || 0
  normalized = filtered.map do |l|
    raw = l[min_indent..].to_s.rstrip
    clean_note_text(raw)
  end

  # If it's a single top-level bullet with no nested bullets, unwrap to plain paragraph
  if normalized.size == 1 && normalized.first.start_with?('- ')
    return normalized.first.sub(/\A-\s+/, '').strip
  end

  # Normalize 4-space nested indents cleanly for kramdown (4 spaces or 2 spaces under `- `)
  out = normalized.map do |ln|
    if ln.match?(/\A( *)(?:-\s+|\d+\.\s+)/)
      ln
    else
      "- #{ln.strip}"
    end
  end
  out.join("\n")
end

# Parse a leading Markdown link `[Label](URL)` supporting balanced parentheses in URLs
def parse_leading_md_link(str)
  return [str, nil] unless str.start_with?('[')

  close_bracket = str.index(']')
  return [str, nil] unless close_bracket

  inner_label = str[1...close_bracket]
  rest = str[(close_bracket + 1)..].to_s

  if rest.start_with?('(')
    depth = 0
    end_paren = nil
    rest.each_char.with_index do |ch, idx|
      if ch == '('
        depth += 1
      elsif ch == ')'
        depth -= 1
        if depth == 0
          end_paren = idx
          break
        end
      end
    end
    if end_paren
      url_raw = rest[1...end_paren].strip
      trailing = rest[(end_paren + 1)..].to_s
      return ["#{inner_label}#{trailing}".strip, (url_raw.empty? ? nil : url_raw)]
    end
  end

  ["#{inner_label}#{rest}".strip, nil]
end

def parse_entry(year_str, header_line, sub_lines)
  line = header_line.sub(/\A-\s+/, '').strip

  # Extract inline #tags at the end of the header line
  inline_tags_info = {}
  if (tm = line.match(/((?:\s+#[a-z0-9_?+-]+)+)\s*\z/i))
    inline_tags_info = parse_tags(tm[1])
    line = line[0...tm.begin(0)].strip
  end

  # Extract leading date (YYYY-MM-DD, YYYY-MM, YYYY-MM-xx, YYYY-0x, YYYY-MM to YYYY-MM, YYYY)
  read_date = year_str
  if (dm = line.match(/\A(\d{4}(?:-(?:\d{2}|0x)(?:-(?:\d{2}|xx|2x))?)?(?:\s+to\s+\d{4}-\d{2})?|\d{4}-\d{2}\?):\s*(.+)\z/i))
    read_date = dm[1].strip
    line = dm[2].strip
  end

  # Extract Markdown link `[Label](URL)` or `[Label]()` or `[Label]` (supporting parens in URLs)
  label, url = parse_leading_md_link(line)

  authors, title, pub_year, edition_note = split_authors_and_title(label)

  entry = {
    'id' => nil,
    'read_date' => read_date,
    'title' => title
  }
  entry['authors'] = authors unless authors.empty?
  entry['year'] = pub_year if pub_year
  entry['edition'] = edition_note if edition_note
  entry['language'] = inline_tags_info[:language] if inline_tags_info[:language]
  entry['format'] = inline_tags_info[:format] if inline_tags_info[:format]
  entry['reread'] = true if inline_tags_info[:reread]
  entry['url'] = url if url

  # Parse sub_lines
  review_blocks = []
  spoiler_lines = []
  i = 0
  while i < sub_lines.size
    raw_line = sub_lines[i]
    # Expand tabs to 4 spaces
    expanded = raw_line.gsub("\t", '    ')
    indent = expanded[/\A */].length
    stripped = expanded.strip

    if stripped.empty?
      i += 1
      next
    end

    # Top-level sub-bullets of the book entry (usually indent 4, occasionally 5)
    if indent <= 6 && stripped.start_with?('- ')
      content = stripped.sub(/\A-\s+/, '').strip

      # Ignore TODO or local Reading/ highlights
      if content.match?(/\ATODO\z/i) || content.match?(/\A\[highlights[^\]]*\]\(Reading\//i)
        i += 1
        next
      elsif content.match?(/\A\d{4}\z/)
        entry['year'] = content.to_i
        i += 1
        next
      elsif (m = content.match(/\Alanguage:\s*(.+)\z/i))
        entry['language'] = m[1].strip
        i += 1
        next
      elsif (m = content.match(/\Asubtitle:\s*(.+)\z/i))
        entry['subtitle'] = m[1].strip
        i += 1
        next
      elsif (m = content.match(/\Atags:\s*(.+)\z/i))
        tinfo = parse_tags(m[1])
        entry['reread'] = true if tinfo[:reread]
        entry['format'] ||= tinfo[:format] if tinfo[:format]
        entry['language'] ||= tinfo[:language] if tinfo[:language]
        i += 1
        next
      elsif (m = content.match(/\Arating:\s*(\d(?:\.\d)?)\s*\/\s*5\z/i))
        r = m[1].to_f
        entry['rating'] = (r == r.to_i ? r.to_i : r)
        i += 1
        next
      elsif content.match?(/\Arating:\s*TODO\z/i)
        i += 1
        next
      elsif (m = content.match(/\Anarrated by:\s*(.+)\z/i))
        entry['narrator'] = m[1].strip
        i += 1
        next
      elsif (m = content.match(/\Aauthors?:\s*(.+)\z/i))
        parsed_authors = m[1].split(',').map(&:strip).reject(&:empty?)
        entry['authors'] = parsed_authors unless parsed_authors.empty?
        i += 1
        next
      elsif (m = content.match(/\Aeditor:\s*(.+)\z/i))
        entry['editor'] = m[1].strip
        i += 1
        next
      elsif (m = content.match(/\Apublished by\s+(.+)\z/i))
        entry['publisher'] = m[1].strip
        i += 1
        next
      elsif (m = content.match(/\Anotes:\s*(.*)\z/i))
        inline_note = m[1].strip
        inline_note = nil if inline_note.empty? || inline_note.match?(/\ATODO\z/i)

        # Gather nested lines under NOTES:
        nested = []
        j = i + 1
        while j < sub_lines.size
          n_exp = sub_lines[j].gsub("\t", '    ')
          n_ind = n_exp[/\A */].length
          # Note: Mullaney entry has a slight indentation glitch (7 spaces instead of 8)
          break if !n_exp.strip.empty? && n_ind <= indent && n_exp.strip.start_with?('- ')

          nested << n_exp unless n_exp.strip.empty?
          j += 1
        end

        # Split out any "Big spoilers:" sub-block inside nested notes
        normal_nested = []
        k = 0
        while k < nested.size
          n_line = nested[k]
          n_ind = n_line[/\A */].length
          if n_line.strip.match?(/\A-\s*Big spoilers:\s*\z/i)
            k += 1
            while k < nested.size
              sp_line = nested[k]
              sp_ind = sp_line[/\A */].length
              break if sp_ind <= n_ind

              spoiler_lines << sp_line
              k += 1
            end
          else
            normal_nested << n_line
            k += 1
          end
        end

        if inline_note && normal_nested.empty?
          review_blocks << clean_note_text(inline_note)
        elsif inline_note && !normal_nested.empty?
          rendered = render_bullet_lines(normal_nested)
          review_blocks << [clean_note_text(inline_note), rendered].compact.join("\n\n")
        elsif !normal_nested.empty?
          rendered = render_bullet_lines(normal_nested)
          review_blocks << rendered if rendered
        end

        i = j
        next
      else
        # Free-form note bullet (common in 2013-2018 entries)
        # Collect continuation lines (indented without leading `-`)
        para = content.dup
        j = i + 1
        while j < sub_lines.size
          c_exp = sub_lines[j].gsub("\t", '    ')
          c_strip = c_exp.strip
          break if c_strip.empty? || c_strip.start_with?('- ')

          para << " #{c_strip}"
          j += 1
        end
        review_blocks << "- #{clean_note_text(para)}"
        i = j
        next
      end
    end
    i += 1
  end

  # Infer language if missing for clear French titles
  if !entry['language']
    if entry['url'].to_s.include?('fr.wikipedia.org') ||
       entry['url'].to_s.include?('amazon.fr') ||
       entry['url'].to_s.include?('gallimard.fr') ||
       entry['title'].to_s.match?(/\b(?:Mémoires|Le |La |Les |L'|Du |Des |Nouvelles)\b/)
      entry['language'] = 'French'
    elsif entry['url'].to_s.include?('en.wikipedia.org') ||
          entry['url'].to_s.include?('amazon.com') ||
          entry['title'].to_s.match?(/\b(?:The |A |Of |In |And |To )\b/i)
      entry['language'] = 'English'
    end
  end

  unless review_blocks.empty?
    # If all review blocks are single-item `- text` bullets and there's only 1, unwrap it
    if review_blocks.size == 1 && review_blocks.first.start_with?('- ') && !review_blocks.first.include?("\n")
      entry['review'] = review_blocks.first.sub(/\A-\s+/, '')
    else
      entry['review'] = review_blocks.join("\n")
    end
  end

  unless spoiler_lines.empty?
    sp = render_bullet_lines(spoiler_lines)
    entry['spoilers'] = sp if sp
  end

  # Deterministic, readable slug: author-surname + title
  surname = Array(entry['authors']).first.to_s.split.last.to_s
  base_slug = surname.empty? ? slugify(entry['title']) : slugify("#{surname}-#{entry['title']}")
  entry['id'] = base_slug

  # Reorder keys cleanly
  ordered = {}
  %w[id read_date title subtitle authors editor publisher year edition language format narrator reread rating url cover review spoilers].each do |k|
    ordered[k] = entry[k] if entry.key?(k) && !entry[k].nil?
  end
  ordered
end

text = File.read(SOURCE_PATH)

# 1. Parse "Books I am currently reading"
currently_reading = []
if (cm = text.match(/^## Books I am currently reading\s*$(.*?)^## /m))
  cm[1].lines.each do |ln|
    next unless ln.start_with?('- ')

    raw = ln.sub(/\A-\s+/, '').strip
    next if raw.empty? || raw.match?(/\ATODO\z/i)

    authors, title, pub_year, _ed = split_authors_and_title(raw)
    surname = authors.first.to_s.split.last.to_s
    id = surname.empty? ? slugify(title) : slugify("#{surname}-#{title}")
    item = {
      'id' => "reading-#{id}",
      'title' => title,
      'authors' => authors
    }
    item['year'] = pub_year if pub_year
    currently_reading << item
  end
end

# Enrich the 3 currently reading entries with canonical Wikipedia URLs & years
READING_ENRICHMENT = {
  'The Songs of Distant Earth' => {
    'year' => 1986,
    'language' => 'English',
    'url' => 'https://en.wikipedia.org/wiki/The_Songs_of_Distant_Earth'
  },
  'Moment in Peking' => {
    'year' => 1939,
    'language' => 'English',
    'url' => 'https://en.wikipedia.org/wiki/Moment_in_Peking'
  },
  'The autobiography of John Stuart Mill' => {
    'title' => 'Autobiography',
    'year' => 1873,
    'language' => 'English',
    'url' => 'https://en.wikipedia.org/wiki/Autobiography_(Mill)'
  }
}.freeze

currently_reading.each do |item|
  if (extra = READING_ENRICHMENT[item['title']])
    item['title'] = extra['title'] if extra['title']
    item['year'] = extra['year'] if extra['year']
    item['language'] = extra['language'] if extra['language']
    item['url'] = extra['url'] if extra['url']
  end
end

# 2. Parse "Books I have read"
read_section = text.match(/^## Books I have read\s*$(.*?)^## Books I started/m)
abort 'Could not locate "## Books I have read" section' unless read_section

body = read_section[1]
chunks = body.split(/^### (\d{4})\s*$/)

years_map = {}
used_ids = {}

(1...chunks.length).step(2) do |idx|
  yr = chunks[idx].strip
  sec = chunks[idx + 1]
  entries = []

  lines = sec.lines
  i = 0
  while i < lines.size
    ln = lines[i]
    if ln.start_with?('- ')
      sub_lines = []
      j = i + 1
      while j < lines.size
        break if lines[j].start_with?('- ')

        sub_lines << lines[j]
        j += 1
      end
      entry = parse_entry(yr, ln, sub_lines)

      # Deduplicate IDs across years (for rereads in different years)
      id = entry['id']
      if used_ids[id]
        id = "#{id}-#{yr}"
        suffix = 2
        while used_ids[id]
          id = "#{entry['id']}-#{yr}-#{suffix}"
          suffix += 1
        end
        entry['id'] = id
      end
      used_ids[id] = true

      entries << entry
      i = j
    else
      i += 1
    end
  end

  years_map[yr] = entries
end

FileUtils.mkdir_p(BOOKS_DATA_DIR)

# Write _data/books_reading.yml
reading_yaml = YAML.dump(currently_reading, line_width: 100).sub(/\A---\s*\n/, '')
File.write(READING_DATA_PATH, "# Books currently being read, shown at the top of /pages/books/\n#{reading_yaml}")

total_books = 0
years_map.keys.sort.reverse.each do |yr|
  entries = years_map[yr]
  total_books += entries.size
  out_path = File.join(BOOKS_DATA_DIR, "#{yr}.yml")
  yaml_str = YAML.dump(entries, line_width: 100).sub(/\A---\s*\n/, '')
  File.write(out_path, "# Book reads for #{yr}\n#{yaml_str}")
  puts format('  Wrote %s (%2d books)', out_path.sub("#{ROOT}/", ''), entries.size)
end

puts "Done! Migrated #{total_books} read books across #{years_map.size} years + #{currently_reading.size} currently reading."
