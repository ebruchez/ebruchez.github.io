# frozen_string_literal: true

module BruchezCategoriesData
  SOF_MARKERS = [
    0xC0, 0xC1, 0xC2, 0xC3,
    0xC5, 0xC6, 0xC7,
    0xC9, 0xCA, 0xCB,
    0xCD, 0xCE, 0xCF
  ].freeze

  CATEGORY_META = {
    'Technology' => {
      order: 1,
      icon: 'fas fa-microchip',
      description: 'Computers, operating systems, hardware, web standards, and digital tools.',
      media_layout: 'strip',
      media: [
        {
          src: '/assets/posts/apple1/2x/IMG_0240.webp',
          post_url: '/posts/apple-1-reproduction-part-5-monitor-keyboard-power-up/',
          label: 'Apple-1 Reproduction',
          alt: 'Completed Apple-1 reproduction running on a CRT monitor'
        },
        {
          src: '/assets/posts/televideo-800a/2x/IMG_6692.webp',
          post_url: '/posts/televideo-800a-terminal/',
          label: 'TeleVideo TS-800A',
          alt: 'Restored TeleVideo TS-800A terminal'
        },
        {
          src: '/assets/posts/retro-chip-tester/2x/IMG_8289b.webp',
          post_url: '/posts/apple-1-reproduction-part-3-retro-chip-tester/',
          label: 'Retro Chip Tester',
          alt: 'Retro Chip Tester Professional testing a 7400 logic IC'
        }
      ]
    },
    'Typewriters' => {
      order: 2,
      icon: 'fas fa-keyboard',
      description: 'Mechanical and electronic typewriter restorations, IBM Selectric and Composer machines, and history.',
      media_layout: 'strip',
      media: [
        {
          src: '/assets/posts/yost20/IMG_6297.webp',
          post_url: '/posts/restoring-yost-20/',
          label: 'Yost No. 20',
          alt: 'Restored Yost No. 20 typewriter'
        },
        {
          src: '/assets/posts/ibm-electronic-composer/2x/IMG_1205.webp',
          post_url: '/posts/restoring-ibm-electronic-selectric-composer-1/',
          label: 'IBM Electronic Composer',
          alt: 'IBM Electronic Selectric Composer typesetting machine'
        },
        {
          src: '/assets/posts/hermes-baby-1961/2x/IMG_3376.webp',
          post_url: '/posts/hermes-baby-1961/',
          label: '1961 Hermes Baby',
          alt: 'Seafoam-green 1961 Hermes Baby portable typewriter'
        }
      ]
    },
    'Programming' => {
      order: 3,
      icon: 'fas fa-code',
      description: 'Scala, functional programming, XForms, APIs, and software engineering.',
      media_layout: 'banner',
      media: [
        {
          src: '/assets/posts/scala-on-tessel-2/2x/tessel2.webp',
          post_url: '/posts/scala-on-tessel-2/',
          label: 'Scala on Tessel 2',
          alt: 'Tessel 2 microcontroller board with relay module running Scala'
        }
      ]
    },
    'Music' => {
      order: 4,
      icon: 'fas fa-music',
      description: 'Opera, Pietro Mascagni, 78 rpm audio restoration, concerts, and recordings.',
      media_layout: 'shelf',
      media: [
        {
          src: '/assets/posts/roller/rapsodia01a.webp',
          post_url: '/posts/rapsodia-satanica-in-rome/',
          label: 'Rapsodia Satanica in Rome',
          alt: 'Teatro dell’Opera di Roma playbill for Rapsodia Satanica and Cavalleria Rusticana'
        },
        {
          src: '/assets/posts/roller/stornelli01a.webp',
          post_url: '/posts/amateur-audio-restoration/',
          label: '78 rpm Audio Restoration',
          alt: 'Victrola 78 rpm record label of Pietro Mascagni’s Stornelli Marini sung by Beniamino Gigli',
          shape: 'disc'
        },
        {
          src: '/assets/posts/roller/italianstreet.webp',
          post_url: '/posts/pietro-mascagni-not-doing-too-bad-in-italian-streets/',
          label: 'Pietro Mascagni in Italian Streets',
          alt: 'Italian stone archway and street plaque named after Pietro Mascagni'
        }
      ]
    },
    'Book Reviews' => {
      order: 5,
      icon: 'fas fa-book-open',
      description: 'Reviews and notes on science fiction, history, science, and biographies.',
      media_layout: 'shelf',
      media: [
        {
          src: '/assets/posts/roller/william-poundstone-carl-sagan-01a.webp',
          post_url: '/posts/carl-sagan-a-life-in-the-cosmos/',
          label: 'Carl Sagan: A Life in the Cosmos',
          alt: 'Book cover: Carl Sagan: A Life in the Cosmos by William Poundstone'
        },
        {
          src: '/assets/posts/roller/thehammerofgod01a.webp',
          post_url: '/posts/the-hammer-of-god/',
          label: 'The Hammer of God',
          alt: 'Book cover: The Hammer of God by Arthur C. Clarke'
        },
        {
          src: '/assets/posts/roller/la-damnation-d-edgar-p-jacobs-01a.webp',
          post_url: '/posts/la-damnation-d-edgar-p-jacobs/',
          label: "La Damnation d'Edgar P. Jacobs",
          alt: "Book cover: La Damnation d'Edgar P. Jacobs by Benoît Mouchart and François Rivière"
        },
        {
          src: '/assets/posts/roller/the-climb-01a.webp',
          post_url: '/posts/boukreevs-explanation-the-climb/',
          label: 'The Climb',
          alt: 'Book cover: The Climb by Anatoli Boukreev and G. Weston DeWalt'
        }
      ]
    },
    'Link Blog' => {
      order: 6,
      icon: 'fas fa-link',
      description: 'Short commentary on articles, essays, and ideas from around the web.',
      media_layout: 'split',
      media: [
        {
          src: '/assets/posts/chick-corea/chick-corea.webp',
          post_url: '/posts/chick-corea/',
          label: 'Chick Corea (1941–2021)',
          alt: 'Portrait of Chick Corea at the piano',
          position: 'center 20%'
        },
        {
          src: '/assets/posts/chick-corea/chick-corea-montreux-ticket.webp',
          post_url: '/posts/chick-corea/',
          label: 'Montreux Jazz Festival 2019',
          alt: 'Ticket from Chick Corea’s 2019 Montreux Jazz Festival concert',
          position: 'left center'
        }
      ]
    },
    'Other' => {
      order: 99,
      icon: 'fas fa-compass',
      description: 'Travel, Switzerland, reading plans, society, and miscellaneous notes.',
      media_layout: 'strip',
      media: [
        {
          src: '/assets/posts/vail-resorts/no-ski.webp',
          post_url: '/posts/vail-resorts-epic-coverage-declined/',
          label: "Vail Resorts' Epic Coverage",
          alt: "Illustration from Beware of Vail Resorts' Epic Coverage"
        },
        {
          src: '/assets/posts/roller/speakswiss01.webp',
          post_url: '/posts/do-you-speak-swiss/',
          label: 'Do You Speak Swiss?',
          alt: 'Chalkboard reading Deutsch, Français, Italiano'
        },
        {
          src: '/assets/posts/roller/greentea.webp',
          post_url: '/posts/green-tea/',
          label: 'Green Tea',
          alt: 'Fresh green tea leaves on a stem'
        }
      ]
    }
  }.freeze

  DEFAULT_META = {
    order: 50,
    icon: 'far fa-folder-open',
    description: nil
  }.freeze

  RECENT_PREVIEW_LIMIT = 5

  module_function

  # Pure-Ruby dimension reader for JPEG, PNG, and WebP headers (zero subprocess overhead)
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
    elsif header.byteslice(0, 2) == "\xFF\xD8".b
      File.open(abs_path, 'rb') do |f|
        f.seek(2)
        until f.eof?
          b = f.getbyte
          next unless b == 0xFF

          b = f.getbyte while b == 0xFF
          break if b.nil? || b == 0xD9 || b == 0xDA
          next if b == 0x01 || b.between?(0xD0, 0xD7)

          len_bytes = f.read(2)
          break if len_bytes.nil? || len_bytes.bytesize < 2

          seg_len = len_bytes.unpack1('n')
          break if seg_len < 2

          if SOF_MARKERS.include?(b)
            sof = f.read(5)
            break if sof.nil? || sof.bytesize < 5

            h, w = sof.byteslice(1, 4).unpack('nn')
            return [w, h] if w.positive? && h.positive?
            break
          else
            f.seek(seg_len - 2, IO::SEEK_CUR)
          end
        end
      end
    end
    nil
  rescue StandardError
    nil
  end

  def extract_first_local_image(doc)
    candidates = []
    candidates << doc.data['main_image'] if doc.data['main_image'].is_a?(String)
    if doc.data['image'].is_a?(Hash)
      candidates << doc.data['image']['path']
    elsif doc.data['image'].is_a?(String)
      candidates << doc.data['image']
    end
    body = doc.content.to_s
    body.scan(/!\[[^\]]*\]\(([^)\s]+)|<img[^>]+src=["']([^"']+)/i) do |m1, m2|
      candidates << (m1 || m2)
    end
    candidates.compact.find { |u| u.start_with?('/assets/') }
  end

  def resolve_media(site, meta, docs)
    raw_media = meta[:media]
    layout = meta[:media_layout]

    if raw_media.nil?
      fallback = []
      docs.each do |doc|
        src = extract_first_local_image(doc)
        next unless src

        abs = File.join(site.source, src.sub(%r{\A/}, ''))
        next unless File.exist?(abs)

        fallback << {
          src: src,
          post_url: doc.url,
          label: doc.data['title'].to_s,
          alt: doc.data['title'].to_s
        }
        break if fallback.size >= 3
      end
      raw_media = fallback
      layout = fallback.size >= 3 ? 'strip' : 'banner'
      raw_media = fallback.first(1) if layout == 'banner'
    end

    items = Array(raw_media).filter_map do |item|
      src = item[:src].to_s
      abs = File.join(site.source, src.sub(%r{\A/}, ''))
      next unless File.exist?(abs)

      dims = image_dimensions(abs)
      {
        'src' => src,
        'post_url' => item[:post_url].to_s,
        'label' => item[:label].to_s,
        'alt' => item[:alt].to_s,
        'shape' => item[:shape]&.to_s,
        'position' => item[:position]&.to_s,
        'width' => dims ? dims[0] : nil,
        'height' => dims ? dims[1] : nil
      }
    end

    [layout || 'banner', items]
  end

  def serialize_post(post)
    dt = post.date
    {
      'title' => post.data['title'].to_s,
      'url' => post.url,
      'year' => dt ? dt.strftime('%Y') : '',
      'date_short' => dt ? dt.strftime('%b %Y') : '',
      'date_long' => dt ? dt.strftime('%b %-d, %Y') : '',
      'date_iso' => dt ? dt.xmlschema : '',
      'rating' => post.data['rating'],
      'is_french' => Array(post.data['tags']).include?('french')
    }
  end

  def precompute(site)
    published_posts = site.posts.docs.reject { |p| p.data['published'] == false }
    site.data['categories_total_posts'] = published_posts.size

    years_all = published_posts.filter_map { |p| p.date&.year }
    if years_all.any?
      min_all = years_all.min
      max_all = years_all.max
      site.data['categories_year_span'] = min_all == max_all ? max_all.to_s : "#{min_all}–#{max_all}"
    end

    showcase = []
    by_name = {}
    by_slug = {}

    site.categories.each do |cat_name, raw_docs|
      docs = raw_docs.reject { |p| p.data['published'] == false }.sort_by { |p| p.date || Time.at(0) }.reverse
      next if docs.empty?

      meta = CATEGORY_META[cat_name] || DEFAULT_META
      slug = Jekyll::Utils.slugify(cat_name)
      years = docs.filter_map { |p| p.date&.year }
      year_span = if years.empty?
                    ''
                  elsif years.min == years.max
                    years.max.to_s
                  else
                    "#{years.min}–#{years.max}"
                  end

      items = docs.map { |d| serialize_post(d) }
      grouped_years = []
      items.each do |item|
        yr = item['year']
        if grouped_years.empty? || grouped_years.last['year'] != yr
          grouped_years << { 'year' => yr, 'posts' => [item] }
        else
          grouped_years.last['posts'] << item
        end
      end

      media_layout, media_items = resolve_media(site, meta, docs)

      entry = {
        'name' => cat_name,
        'slug' => slug,
        'url' => "/categories/#{slug}/",
        'order' => meta[:order],
        'icon' => meta[:icon],
        'description' => meta[:description],
        'media_layout' => media_layout,
        'media_items' => media_items,
        'count' => items.size,
        'year_span' => year_span,
        'recent_posts' => items.first(RECENT_PREVIEW_LIMIT),
        'older_posts' => items.drop(RECENT_PREVIEW_LIMIT),
        'posts_by_year' => grouped_years
      }

      showcase << entry
      by_name[cat_name] = entry
      by_slug[slug] = entry
    end

    showcase.sort_by! { |e| [e['order'], -e['count'], e['name'].downcase] }

    site.data['categories_showcase'] = showcase
    site.data['categories_by_name'] = by_name
    site.data['categories_by_slug'] = by_slug
  end
end

Jekyll::Hooks.register :site, :pre_render do |site|
  BruchezCategoriesData.precompute(site)
end
