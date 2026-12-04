# frozen_string_literal: true

require 'date'
require 'uri'
require 'cgi'

module BruchezTypewriters
  ASSETS_REL_DIR = '/assets/pages/typewriters'

  STATUS_LABELS = {
    'restored'    => 'Restored',
    'working'     => 'Working / Cleaned',
    'in_progress' => 'In Progress',
    'to_process'  => 'To Process',
    'parts'       => 'For Parts',
    'sold'        => 'Former / Sold',
    'unknown'     => 'Cataloged'
  }.freeze

  GUIDE_META = {
    'hermes'                 => { 'title' => 'Hermes Typewriters',     'url' => '/pages/typewriter-collection-hermes/' },
    'ibm'                    => { 'title' => 'IBM Typewriters',        'url' => '/pages/typewriter-collection-ibm/' },
    'varityper'              => { 'title' => 'Varityper Collection',   'url' => '/pages/typewriter-collection-varityper/' },
    'accounting'             => { 'title' => 'Accounting Machines',    'url' => '/pages/typewriter-collection-accounting/' },
    'completed_restorations' => { 'title' => 'Completed Restorations', 'url' => '/pages/typewriter-collection-completed-restorations/' },
    'future_restorations'    => { 'title' => 'Future Restorations',    'url' => '/pages/typewriter-collection-future-restorations/' }
  }.freeze

  module_function

  # Fast pure-Ruby WebP / PNG header dimension reader (prevents CLS without external processes)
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

  def resolve_local_image(site_source, raw_path, fallback_w = nil, fallback_h = nil)
    p = raw_path.to_s.strip
    return [nil, nil, nil] if p.empty?

    rel = p.start_with?('/') ? p : "#{ASSETS_REL_DIR}/#{p}"
    abs = File.join(site_source, rel.delete_prefix('/'))
    return [nil, nil, nil] unless File.exist?(abs)

    dims = image_dimensions(abs)
    w = dims ? dims[0] : fallback_w
    h = dims ? dims[1] : fallback_h
    [rel, w, h]
  end

  def norm_brand(s)
    s.to_s.downcase.gsub(/[^a-z0-9]+/, '')
  end

  def norm_serial(s)
    v = s.to_s.strip
    return '' if v.empty? || v =~ /\A(\?+|todo|n\/a|none|unknown)\b/i

    v.downcase.gsub(/[^a-z0-9]/, '')
  end

  def norm_model(s)
    s.to_s.downcase.gsub(/[^a-z0-9]+/, '')
  end

  def slugify(str)
    str.to_s
       .unicode_normalize(:nfd)
       .gsub(/\p{Mn}/, '')
       .downcase
       .gsub(/[^a-z0-9]+/, '-')
       .gsub(/\A-+|-+\z/, '')
  end

  def extract_year_num(year_str)
    s = year_str.to_s.strip
    if (m = s.match(/\A(\d{4})/))
      return m[1].to_i
    elsif (m = s.match(/\A(\d{3})[x?]/i))
      return m[1].to_i * 10
    end

    nil
  end

  def compute_decade(year_str, sheet_decade = nil)
    if (y = extract_year_num(year_str))
      return "#{(y / 10) * 10}s"
    end
    d = sheet_decade.to_s.strip
    return "#{d}s" if d.match?(/\A\d{4}\z/)

    nil
  end

  def classify_status(status_str, for_parts: false)
    return 'parts' if for_parts

    s = status_str.to_s.strip.downcase
    return 'unknown' if s.empty?
    return 'sold' if s.include?('sold') || s.include?('given away')
    return 'parts' if s == 'parts'
    return 'restored' if s.include?('restored')
    return 'working' if s.include?('works') || s.include?('serviced') || s.include?('clean')
    return 'in_progress' if s.include?('in progress')
    return 'to_process' if s.include?('to process') || s.include?('displayable')

    'unknown'
  end

  def format_description_html(raw_text, converter)
    text = raw_text.to_s.strip
    return '' if text.empty?

    if converter
      converter.convert(text)
    else
      "<p>#{CGI.escapeHTML(text).gsub("\n", '<br>')}</p>"
    end
  end

  def thematic_guides_for(machine)
    guides = []
    brand_lc = machine['brand'].to_s.downcase
    model_lc = machine['model'].to_s.downcase

    if brand_lc.include?('hermes') || brand_lc.include?('paillard') || brand_lc == 'ruf'
      guides << GUIDE_META['hermes'].dup
    end
    if brand_lc.include?('ibm')
      guides << GUIDE_META['ibm'].dup
    end
    if brand_lc.include?('varityper') || brand_lc.include?('vari-typer') || brand_lc.include?('hammond')
      guides << GUIDE_META['varityper'].dup
    end
    if machine['accounting'] || model_lc.include?('accounting') || model_lc.include?('bookkeeping') || model_lc.include?('adder')
      guides << GUIDE_META['accounting'].dup
    end
    guides
  end

  def normalize_internal_post_url(rel_path, post_by_url)
    return rel_path if post_by_url[rel_path]

    if (m = rel_path.match(%r{\A/\d{4}/\d{2}/([^/]+)\.html\z}))
      cand = "/posts/#{m[1]}/"
      return cand if post_by_url[cand]
    end
    rel_path
  end

  def extract_links(raw_links, related_posts, post_by_url)
    blog_links = []
    external_links = []

    Array(raw_links).each do |lnk|
      u = lnk['url'].to_s.strip
      next if u.empty?

      raw_t = lnk['title'].to_s.strip
      if u.include?('blog.bruchez.name')
        rel_path = u.sub(%r{\Ahttps?://blog\.bruchez\.name}, '')
        next if rel_path.start_with?('/pages/typewriter-collection-')

        norm_url = normalize_internal_post_url(rel_path, post_by_url)
        post = post_by_url[norm_url]
        disp_title = (raw_t.empty? || raw_t.casecmp('blog post').zero?) && post ? post.data['title'].to_s : raw_t
        blog_links << { 'title' => disp_title, 'url' => norm_url } unless blog_links.any? { |b| b['url'] == norm_url }
      elsif u.include?('typewriterdatabase.com') && raw_t.casecmp('public photo album').zero?
        # Skip accidental cross-entry TWDB URL pasted into a photo album field
        next
      else
        external_links << { 'title' => raw_t, 'url' => u }
      end
    end

    Array(related_posts).each do |p_url|
      next if blog_links.any? { |b| b['url'] == p_url }

      post = post_by_url[p_url]
      blog_links << { 'title' => post ? post.data['title'].to_s : p_url, 'url' => p_url }
    end

    [blog_links, external_links]
  end

  def reconcile(twdb_list, sheet_list, overrides)
    overrides_by_seq = Hash(overrides['by_seq'] || {})
    twdb_by_id = {}
    twdb_list.each { |t| twdb_by_id[t['twdb_id'].to_i] = t if t['twdb_id'] }

    matches_by_twdb = {}
    matched_sheet_rows = {}

    # Pass 1: explicit twdb_id in Sheet or overrides
    sheet_list.each do |s|
      tid = s['twdb_id']&.to_i
      if tid.nil? && s['seq'] && (ov = overrides_by_seq[s['seq']] || overrides_by_seq[s['seq'].to_s])
        tid = ov['twdb_id']&.to_i
      end
      next unless tid && twdb_by_id[tid] && !matches_by_twdb[tid]

      matches_by_twdb[tid] = s
      matched_sheet_rows[s['sheet_row']] = true
    end

    # Pass 2: normalized (brand, serial) match against My Collection
    twdb_collection = twdb_list.select { |t| t['collection_status'].to_s.downcase == 'my collection' }
    sheet_list.each do |s|
      next if matched_sheet_rows[s['sheet_row']]

      ss = norm_serial(s['serial'])
      next if ss.length < 3

      sb = norm_brand(s['manufacturer'])
      cands = twdb_collection.select do |t|
        next if matches_by_twdb[t['twdb_id'].to_i]

        ts = norm_serial(t['serial'])
        next if ts.empty?

        tb = norm_brand(t['brand'])
        brand_ok = sb.empty? || tb.empty? || tb.include?(sb) || sb.include?(tb)
        brand_ok && (ts == ss || (ts.length >= 5 && ss.length >= 5 && (ts.end_with?(ss) || ss.end_with?(ts))))
      end

      if cands.size == 1
        matches_by_twdb[cands.first['twdb_id'].to_i] = s
        matched_sheet_rows[s['sheet_row']] = true
      end
    end

    # Pass 3: unique (brand, model, year) match
    sheet_list.each do |s|
      next if matched_sheet_rows[s['sheet_row']]

      sb = norm_brand(s['manufacturer'])
      sm = norm_model(s['model'])
      sy = s['year'].to_s.strip
      next if sb.empty? || sm.empty? || sy.empty?

      cands = twdb_collection.select do |t|
        next if matches_by_twdb[t['twdb_id'].to_i]

        norm_brand(t['brand']) == sb && norm_model(t['model']) == sm && t['year'].to_s.strip == sy
      end

      next unless cands.size == 1

      sheet_dups = sheet_list.count do |other|
        !matched_sheet_rows[other['sheet_row']] &&
          norm_brand(other['manufacturer']) == sb &&
          norm_model(other['model']) == sm &&
          other['year'].to_s.strip == sy
      end
      next unless sheet_dups == 1

      matches_by_twdb[cands.first['twdb_id'].to_i] = s
      matched_sheet_rows[s['sheet_row']] = true
    end

    unmatched_sheet = sheet_list.reject { |s| matched_sheet_rows[s['sheet_row']] }
    [matches_by_twdb, unmatched_sheet]
  end

  def build_all(site)
    twdb_list = Array(site.data['typewriters_twdb'])
    sheet_list = Array(site.data['typewriters_sheet'])
    overrides = site.data['typewriters_overrides'].is_a?(Hash) ? site.data['typewriters_overrides'] : {}
    overrides_by_twdb = Hash(overrides['by_twdb_id'] || {})
    overrides_by_seq = Hash(overrides['by_seq'] || {})

    converter = site.find_converter_instance(Jekyll::Converters::Markdown)
    post_by_url = site.posts.docs.each_with_object({}) { |d, h| h[d.url] = d }
    matches_by_twdb, unmatched_sheet = reconcile(twdb_list, sheet_list, overrides)

    machines = []

    # 1. All TWDB galleries (enriched with matched Sheet row + overrides)
    twdb_list.each do |t|
      tid = t['twdb_id'].to_i
      s = matches_by_twdb[tid]
      seq_ov = s && s['seq'] ? (overrides_by_seq[s['seq']] || overrides_by_seq[s['seq'].to_s] || {}) : {}
      twdb_ov = overrides_by_twdb[tid] || overrides_by_twdb[tid.to_s] || {}
      ov = seq_ov.merge(twdb_ov)
      next if ov['hidden'] == true

      brand = (ov['brand'] || t['brand'] || s&.dig('manufacturer')).to_s.strip
      model = (ov['model'] || t['model'] || s&.dig('model')).to_s.strip
      year = (ov['year'] || t['year'] || s&.dig('year')).to_s.strip
      serial = (ov['serial'] || t['serial'] || s&.dig('serial')).to_s.strip
      serial = '' if serial =~ /\A(\?+|todo|n\/a|tbd|unknown|find it)\b/i

      status_raw = (ov['status'] || s&.dig('status')).to_s.strip
      status_group = classify_status(status_raw, for_parts: s&.dig('for_parts') == true)
      is_sighting = t['collection_status'].to_s.downcase == 'sightings'
      bucket = if is_sighting
                 'sightings'
               elsif %w[sold parts].include?(status_group)
                 'former'
               else
                 'collection'
               end

      slug = (ov['slug'] || t['slug']).to_s.strip
      title = [year, brand, model].reject(&:empty?).join(' ')

      hero_src = ov['hero_image'] || t['hero_image']
      hero_url, hero_w, hero_h = resolve_local_image(site.source, hero_src, t['hero_width'], t['hero_height'])
      tf_url, tf_w, tf_h = resolve_local_image(site.source, t['typeface_image'], t['typeface_width'], t['typeface_height'])

      blog_links, external_links = extract_links(t['links'], ov['related_posts'], post_by_url)

      machine = {
        'id' => "twdb-#{tid}",
        'slug' => slug,
        'url' => "/typewriters/#{slug}/",
        'has_detail_page' => true,
        'title' => title,
        'brand' => brand,
        'model' => model,
        'year' => year,
        'year_num' => extract_year_num(year) || 9999,
        'decade' => compute_decade(year, s&.dig('decade')),
        'serial' => serial,
        'typeface' => (ov['typeface'] || s&.dig('typeface')).to_s.strip,
        'machine_type' => (ov['machine_type'] || s&.dig('machine_type')).to_s.strip,
        'status' => status_raw,
        'status_group' => status_group,
        'status_label' => STATUS_LABELS[status_group],
        'weight_lbs' => s&.dig('weight_lbs'),
        'weight_with_case_lbs' => s&.dig('weight_with_case_lbs'),
        'acquisition_date' => s&.dig('acquisition_date').to_s.strip,
        'seq' => s&.dig('seq'),
        'accounting' => s&.dig('accounting') == true,
        'source' => s ? 'both' : 'twdb_only',
        'bucket' => bucket,
        'on_twdb' => true,
        'twdb_id' => tid,
        'twdb_url' => t['twdb_url'],
        'collection_status' => t['collection_status'],
        'photo_count' => t['photo_count'].to_i,
        'created_at' => t['created_at'].to_s.strip,
        'updated_at' => t['updated_at'].to_s.strip,
        'hero_url' => hero_url,
        'hero_width' => hero_w,
        'hero_height' => hero_h,
        'typeface_url' => tf_url,
        'typeface_width' => tf_w,
        'typeface_height' => tf_h,
        'description_raw' => t['description'].to_s.strip,
        'description_html' => format_description_html(t['description'], converter),
        'notes_html' => format_description_html(ov['notes'], converter),
        'blog_links' => blog_links,
        'external_links' => external_links,
        'featured' => ov['featured'] == true
      }
      machine['thematic_guides'] = thematic_guides_for(machine)
      machines << machine
    end

    # 2. Sheet-only typewriters (not yet on TWDB, also given individual detail pages)
    unmatched_sheet.each do |s|
      seq = s['seq']
      ov = (seq ? (overrides_by_seq[seq] || overrides_by_seq[seq.to_s]) : nil) || {}
      next if ov['hidden'] == true

      brand = (ov['brand'] || s['manufacturer']).to_s.strip
      model = (ov['model'] || s['model']).to_s.strip
      year = (ov['year'] || s['year']).to_s.strip
      serial = (ov['serial'] || s['serial']).to_s.strip
      serial = '' if serial =~ /\A(\?+|todo|n\/a|tbd|unknown|find it)\b/i

      status_raw = (ov['status'] || s['status']).to_s.strip
      status_group = classify_status(status_raw, for_parts: s['for_parts'] == true)
      bucket = %w[sold parts].include?(status_group) ? 'former' : 'backlog'

      id_token = seq ? "seq-#{seq}" : "row-#{s['sheet_row']}"
      slug = (ov['slug'] || slugify([year, brand, model, id_token].reject(&:empty?).join('-'))).to_s.strip
      title = [year, brand, model].reject(&:empty?).join(' ')

      hero_url, hero_w, hero_h = resolve_local_image(site.source, ov['hero_image'])
      blog_links, external_links = extract_links(ov['links'], ov['related_posts'], post_by_url)

      machine = {
        'id' => id_token,
        'slug' => slug,
        'url' => "/typewriters/#{slug}/",
        'has_detail_page' => true,
        'title' => title,
        'brand' => brand,
        'model' => model,
        'year' => year,
        'year_num' => extract_year_num(year) || 9999,
        'decade' => compute_decade(year, s['decade']),
        'serial' => serial,
        'typeface' => (ov['typeface'] || s['typeface']).to_s.strip,
        'machine_type' => (ov['machine_type'] || s['machine_type']).to_s.strip,
        'status' => status_raw,
        'status_group' => status_group,
        'status_label' => STATUS_LABELS[status_group],
        'weight_lbs' => s['weight_lbs'],
        'weight_with_case_lbs' => s['weight_with_case_lbs'],
        'acquisition_date' => s['acquisition_date'].to_s.strip,
        'seq' => seq,
        'accounting' => s['accounting'] == true,
        'source' => 'sheet_only',
        'bucket' => bucket,
        'on_twdb' => false,
        'twdb_flag' => s['twdb_flag'].to_s.strip,
        'photo_count' => 0,
        'updated_at' => s['acquisition_date'].to_s.strip,
        'hero_url' => hero_url,
        'hero_width' => hero_w,
        'hero_height' => hero_h,
        'description_raw' => '',
        'description_html' => '',
        'notes_html' => format_description_html(ov['notes'], converter),
        'blog_links' => blog_links,
        'external_links' => external_links,
        'featured' => ov['featured'] == true
      }
      machine['thematic_guides'] = thematic_guides_for(machine)
      machines << machine
    end

    # Default sort: brand A-Z, then year ascending, then model A-Z
    machines.sort_by! do |m|
      [m['brand'].downcase, m['year_num'], m['model'].downcase, m['id']]
    end

    # Compute stats
    coll = machines.select { |m| m['bucket'] == 'collection' }
    backlog = machines.select { |m| m['bucket'] == 'backlog' }
    former = machines.select { |m| m['bucket'] == 'former' }
    sightings = machines.select { |m| m['bucket'] == 'sightings' }

    brand_counts = Hash.new(0)
    decade_counts = Hash.new(0)
    type_counts = Hash.new(0)
    years_valid = []

    machines.each do |m|
      brand_counts[m['brand']] += 1 unless m['brand'].empty?
      decade_counts[m['decade']] += 1 if m['decade']
      type_counts[m['machine_type']] += 1 unless m['machine_type'].empty?
      years_valid << m['year_num'] if m['bucket'] == 'collection' && m['year_num'] < 9999
    end

    stats = {
      'total_all' => machines.size,
      'total_collection' => coll.size,
      'total_backlog' => backlog.size,
      'total_former' => former.size,
      'total_sightings' => sightings.size,
      'total_on_twdb' => machines.count { |m| m['on_twdb'] },
      'total_restored_or_working' => (coll + backlog).count { |m| %w[restored working].include?(m['status_group']) },
      'total_photos_on_twdb' => coll.sum { |m| m['photo_count'].to_i },
      'year_min' => years_valid.min,
      'year_max' => years_valid.max,
      'brands_count' => coll.map { |m| m['brand'] }.reject(&:empty?).uniq.size,
      'brands' => brand_counts.sort_by { |k, _| k.downcase }.map { |k, v| { 'name' => k, 'count' => v } },
      'decades' => decade_counts.keys.sort,
      'machine_types' => type_counts.keys.sort
    }

    [machines, stats]
  end

  def clean_blog_title(raw)
    raw.to_s
       .sub(/\ABlog post\s*[:"]?\s*/i, '')
       .sub(/\A"|"\z/, '')
       .strip
  end

  def short_blog_label(url, raw_title, total_count, has_overview)
    return '3D Feet' if url.include?('3d-printing-replacement-typewriter-feet')
    return 'Shipping Pt 2' if url.include?('typewriter-shipping-update')
    return 'Shipping Pt 1' if url.include?('typewriter-shipping')
    return 'Restoration' if url.include?('restoring-yost-20')

    cleaned = clean_blog_title(raw_title)
    return 'Blog' if total_count <= 1

    if (m = cleaned.match(/Part\s+(\d+)\s*\z/i))
      pt = m[1]
      return cleaned =~ /\ARestoring\b/i && has_overview ? "Restore Pt #{pt}" : "Blog Pt #{pt}"
    end
    'Blog'
  end

  def classify_external_pill(raw_title, url)
    t = raw_title.to_s.strip
    u = url.to_s

    if u.include?('reddit.com')
      return ['ref', 'Reddit']
    elsif u.include?('archive.org') && !u.include?('web.archive.org')
      lbl = if t.match?(/catalog/i)
              'Catalog'
            elsif t.match?(/manual|instruction|care/i)
              'Manual'
            else
              'Archive.org'
            end
      return ['ref', lbl]
    elsif u.include?('antikeychop.com')
      return ['ref', 'Antikey Chop']
    elsif u.include?('davistypewriters')
      return ['ref', 'Davis TW']
    elsif u.include?('web.archive.org') || u.include?('geocities.com')
      return ['ref', 'History']
    elsif u.include?('mocanyc.org')
      return ['ref', 'MOCA']
    elsif u.include?('powerhouse.com.au')
      return ['ref', 'Powerhouse']
    end

    lbl = if t.match?(/\bbefore\b|\binitial\b|\bfirst pictures\b/i)
            'Before'
          elsif t.match?(/\bpacking\b|\bshipping\b/i)
            'Shipping'
          elsif t.match?(/\bcover\b/i)
            'Cover'
          elsif t.match?(/\bpcb/i)
            'PCBs'
          elsif t.match?(/\bin progress\b|\bduring\b|\bfixing\b|\bsoundproofing\b|\bsticky\b/i)
            'Progress'
          elsif t.match?(/\brestored\b/i)
            'Restored'
          elsif t.match?(/\bafter\b|\bclean/i)
            'Cleaned'
          elsif t.match?(/\bcompanion\b/i)
            'Companion'
          elsif t.match?(/\bstand\b/i)
            'On Stand'
          elsif u.include?('photos.app.goo.gl') || u.include?('photos.google.com') || t.match?(/photo|album|pictures|part \d+/i)
            'Photos'
          else
            t.empty? ? 'Link' : t
          end
    ['photos', lbl]
  end

  def disambiguate_pill_labels!(pills)
    counts = Hash.new(0)
    pills.each { |p| counts[p['label']] += 1 }
    seen = Hash.new(0)
    pills.each do |p|
      lbl = p['label']
      next unless counts[lbl] > 1

      seen[lbl] += 1
      p['label'] = "#{lbl} #{seen[lbl]}"
    end
  end

  def enrich_guide_card(entry, guide_key, by_twdb, by_seq, converter, site_source)
    return nil unless entry.is_a?(Hash)

    if entry['standalone'] == true
      title = entry['title'].to_s.strip
      img_url, img_w, img_h = resolve_local_image(site_source, entry['image'])
      pills = Array(entry['extra_links']).filter_map do |lnk|
        u = lnk['url'].to_s.strip
        next if u.empty?

        kind, default_lbl = classify_external_pill(lnk['title'].to_s, u)
        {
          'kind' => lnk['kind'] || kind,
          'label' => (lnk['label'] || default_lbl).to_s.strip,
          'url' => u,
          'title' => (lnk['title'] || lnk['label'] || default_lbl).to_s.strip,
          'external' => !u.start_with?('/')
        }
      end

      return {
        'id' => (entry['id'] || slugify(title)).to_s.strip,
        'standalone' => true,
        'url' => nil,
        'title' => title,
        'year' => entry['year'].to_s.strip,
        'serial' => '',
        'typeface' => '',
        'status_group' => 'unknown',
        'status_label' => entry['badge'].to_s.strip,
        'on_twdb' => false,
        'photo_count' => 0,
        'image_url' => img_url,
        'image_width' => img_w,
        'image_height' => img_h,
        'image_position' => entry['image_position'].to_s.strip,
        'blurb_raw' => entry['blurb'].to_s.strip,
        'blurb_html' => format_description_html(entry['blurb'], converter),
        'pills' => pills
      }
    end

    m = if entry['twdb_id']
          by_twdb[entry['twdb_id'].to_i]
        elsif entry['seq']
          by_seq[entry['seq'].to_i]
        end

    unless m
      Jekyll.logger.warn('TypewriterGuides:', "Unmatched entry in #{guide_key}: #{entry.inspect}")
      return nil
    end

    # Ensure the machine's detail page links back to every curated guide that features it
    if (gmeta = GUIDE_META[guide_key]) && m['thematic_guides'].none? { |g| g['url'] == gmeta['url'] }
      m['thematic_guides'] << gmeta.dup
    end

    sec_specs = Array(entry['secondary_twdb'])
    sec_machines = sec_specs.filter_map do |sp|
      sm = by_twdb[sp['twdb_id'].to_i]
      if sm && (gmeta = GUIDE_META[guide_key]) && sm['thematic_guides'].none? { |g| g['url'] == gmeta['url'] }
        sm['thematic_guides'] << gmeta.dup
      end
      sm ? [sp, sm] : nil
    end

    title = (entry['title'] || m['title']).to_s.strip
    img_src = entry['image'] || m['hero_url']
    img_url, img_w, img_h = resolve_local_image(site_source, img_src, m['hero_width'], m['hero_height'])

    typeface_disp = m['typeface'].to_s.strip
    typeface_disp = '' if %w[varied n/a ??? todo].include?(typeface_disp.downcase)

    link_label_overrides = entry['link_labels'].is_a?(Hash) ? entry['link_labels'] : {}
    pills = []

    # 1. Secondary /typewriters/ unit pages (e.g. Selectric unit in MT/SR or MT/SC)
    sec_machines.each do |(sp, sm)|
      lbl = (sp['detail_label'] || sm['model']).to_s.strip
      pills << {
        'kind' => 'unit',
        'label' => "#{lbl} →",
        'url' => sm['url'],
        'title' => "View #{sm['title']} detail page",
        'external' => false
      }
    end

    # 2. Internal blog posts (deduplicated across primary + secondary units)
    all_blogs = (Array(m['blog_links']) + sec_machines.flat_map { |(_, sm)| Array(sm['blog_links']) })
                .uniq { |b| b['url'] }
    non_feet_blogs = all_blogs.reject { |b| b['url'].include?('3d-printing-replacement-typewriter-feet') }
    has_overview = non_feet_blogs.any? { |b| !clean_blog_title(b['title']).match?(/Part\s+\d+\s*\z/i) }
    all_blogs.each do |b|
      custom_lbl = link_label_overrides[b['url']]
      full_title = clean_blog_title(b['title'])
      pills << {
        'kind' => 'blog',
        'label' => custom_lbl || short_blog_label(b['url'], b['title'], non_feet_blogs.size, has_overview),
        'url' => b['url'],
        'title' => full_title.empty? ? 'Read blog post' : full_title,
        'external' => false
      }
    end

    # 3. Typeface specimen jump link when available
    if m['typeface_url']
      pills << {
        'kind' => 'specimen',
        'label' => 'Specimen',
        'url' => "#{m['url']}#typeface-specimen",
        'title' => "View typeface specimen for #{title}",
        'external' => false
      }
    end

    # 4. External photo albums & reference links (deduplicated across primary, secondary, and extra_links)
    combined_ext = Array(m['external_links']) +
                   sec_machines.flat_map { |(_, sm)| Array(sm['external_links']) } +
                   Array(entry['extra_links'])
    all_ext = combined_ext.uniq { |e| e['url'].to_s.strip }

    photo_pills = []
    ref_pills = []
    all_ext.each do |ext|
      u = ext['url'].to_s.strip
      next if u.empty?

      raw_t = ext['title'].to_s.strip
      kind, default_lbl = classify_external_pill(raw_t, u)
      final_kind = ext['kind'] || kind
      lbl = link_label_overrides[u] || ext['label'] || default_lbl
      pill = {
        'kind' => final_kind,
        'label' => lbl.to_s.strip,
        'url' => u,
        'title' => raw_t.empty? ? lbl.to_s.strip : raw_t,
        'external' => !u.start_with?('/')
      }
      if final_kind == 'ref'
        ref_pills << pill
      else
        photo_pills << pill
      end
    end

    disambiguate_pill_labels!(photo_pills)
    disambiguate_pill_labels!(ref_pills)

    stage_order = {
      'before' => 1, 'photos' => 2, 'cover' => 3, 'shipping' => 4,
      'pcbs' => 5, 'progress' => 6, 'cleaned' => 7, 'restored' => 8,
      'on' => 9, 'companion' => 10
    }
    photo_pills.sort_by!.with_index do |p, idx|
      base = p['label'].to_s.downcase.split(/\s+|\(/).first
      [stage_order[base] || 50, idx]
    end
    pills.concat(photo_pills)
    pills.concat(ref_pills)

    # 5. TWDB gallery links (primary + any secondary units)
    if m['twdb_url']
      base_twdb = (entry['primary_twdb_label'] || 'TWDB').to_s.strip
      cnt = m['photo_count'].to_i
      pills << {
        'kind' => 'twdb',
        'label' => cnt.positive? ? "#{base_twdb} · #{cnt}" : base_twdb,
        'url' => m['twdb_url'],
        'title' => "View #{m['title']} on The Typewriter Database#{cnt.positive? ? " (#{cnt} photos)" : ''}",
        'external' => true
      }
    end
    sec_machines.each do |(sp, sm)|
      next unless sm['twdb_url']

      base_twdb = (sp['twdb_label'] || "TWDB (#{sm['model']})").to_s.strip
      cnt = sm['photo_count'].to_i
      pills << {
        'kind' => 'twdb',
        'label' => cnt.positive? ? "#{base_twdb} · #{cnt}" : base_twdb,
        'url' => sm['twdb_url'],
        'title' => "View #{sm['title']} on The Typewriter Database#{cnt.positive? ? " (#{cnt} photos)" : ''}",
        'external' => true
      }
    end

    total_twdb_photos = m['photo_count'].to_i + sec_machines.sum { |(_, sm)| sm['photo_count'].to_i }

    {
      'id' => (entry['id'] || m['slug']).to_s.strip,
      'standalone' => false,
      'url' => m['url'],
      'title' => title,
      'year' => m['year'],
      'serial' => m['serial'],
      'typeface' => typeface_disp,
      'status_group' => m['status_group'],
      'status_label' => m['status_label'],
      'on_twdb' => m['on_twdb'],
      'photo_count' => total_twdb_photos,
      'image_url' => img_url,
      'image_width' => img_w,
      'image_height' => img_h,
      'image_position' => entry['image_position'].to_s.strip,
      'blurb_raw' => entry['blurb'].to_s.strip,
      'blurb_html' => format_description_html(entry['blurb'], converter),
      'pills' => pills
    }
  end

  def enrich_guides(site, machines)
    raw_guides = site.data['typewriter_guides']
    return [{}, {}] unless raw_guides.is_a?(Hash) && !raw_guides.empty?

    converter = site.find_converter_instance(Jekyll::Converters::Markdown)
    by_twdb = {}
    by_seq = {}
    machines.each do |m|
      by_twdb[m['twdb_id'].to_i] = m if m['twdb_id']
      by_seq[m['seq'].to_i] = m if m['seq']
    end

    enriched = {}
    guide_stats = {}

    raw_guides.each do |guide_key, raw_val|
      all_cards = []

      if raw_val.is_a?(Array)
        cards = raw_val.filter_map { |e| enrich_guide_card(e, guide_key, by_twdb, by_seq, converter, site.source) }
        enriched[guide_key] = cards
        all_cards = cards
      elsif raw_val.is_a?(Hash)
        sec_hash = {}
        raw_val.each do |sec_key, items|
          next unless items.is_a?(Array)

          cards = items.filter_map { |e| enrich_guide_card(e, guide_key, by_twdb, by_seq, converter, site.source) }
          sec_hash[sec_key] = cards
          all_cards.concat(cards)
        end
        enriched[guide_key] = sec_hash
      end

      machine_cards = all_cards.reject { |c| c['standalone'] }
      guide_stats[guide_key] = {
        'total_machines' => machine_cards.size,
        'twdb_count' => machine_cards.count { |c| c['on_twdb'] },
        'twdb_photos' => machine_cards.sum { |c| c['photo_count'].to_i }
      }
    end

    [enriched, guide_stats]
  end

  def register_incremental_dependencies(site)
    regen = site.respond_to?(:regenerator) ? site.regenerator : nil
    return if regen.nil? || regen.disabled?

    data_deps = Dir.glob(site.in_source_dir('_data/typewriters_*.yml')) +
                Dir.glob(site.in_source_dir('_data/typewriter_guides/*.yml'))

    site.pages.each do |page|
      layout = page.data['layout'].to_s
      next unless %w[typewriters typewriter-guide].include?(layout)

      page_path = site.in_source_dir(page.relative_path)
      data_deps.each { |dep| regen.add_dependency(page_path, dep) }
    end
  end

  class TypewriterPage < Jekyll::PageWithoutAFile
    def initialize(site, machine, prev_machine, next_machine)
      @site = site
      @base = site.source
      @dir = "typewriters/#{machine['slug']}"
      @name = 'index.html'

      process(@name)
      self.data = {
        'layout' => 'typewriter',
        'title' => machine['title'],
        'description' => build_meta_description(machine),
        'image' => machine['hero_url'],
        'machine' => machine,
        'prev_machine' => prev_machine,
        'next_machine' => next_machine,
        'comments' => true,
        'breadcrumb' => [
          { 'label' => 'Home', 'url' => '/' },
          { 'label' => 'Typewriters', 'url' => '/typewriters/' }
        ]
      }.compact
      self.content = ''
    end

    private

    def build_meta_description(m)
      parts = [m['title']]
      parts << "Serial ##{m['serial']}" unless m['serial'].to_s.empty?
      parts << m['machine_type'] unless m['machine_type'].to_s.empty?
      parts << "Status: #{m['status_label']}" if m['status_group'] && m['status_group'] != 'unknown'
      "From Erik Bruchez's typewriter collection: #{parts.join(' · ')}."
    end
  end

  class Generator < Jekyll::Generator
    safe true
    priority :high

    def generate(site)
      machines, stats = BruchezTypewriters.build_all(site)
      guides_enriched, guides_stats = BruchezTypewriters.enrich_guides(site, machines)
      site.data['typewriters'] = machines
      site.data['typewriters_stats'] = stats
      site.data['typewriter_guides_enriched'] = guides_enriched
      site.data['typewriter_guides_stats'] = guides_stats

      detail_machines = machines.select { |m| m['has_detail_page'] }
      detail_machines.each_with_index do |m, idx|
        prev_m = idx.positive? ? detail_machines[idx - 1] : nil
        next_m = idx < detail_machines.size - 1 ? detail_machines[idx + 1] : nil
        site.pages << TypewriterPage.new(site, m, prev_m, next_m)
      end
    end
  end
end

Jekyll::Hooks.register :site, :post_render do |site|
  BruchezTypewriters.register_incremental_dependencies(site)
end
