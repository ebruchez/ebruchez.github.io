(() => {
  'use strict';

  const controls = document.getElementById('books-controls');
  const logRoot = document.getElementById('books-log-root');
  if (!controls || !logRoot) return;

  const yearButtons = Array.from(controls.querySelectorAll('[data-year-filter]'));
  const chipButtons = Array.from(controls.querySelectorAll('.books-chip[data-filter-key]'));
  const searchInput = document.getElementById('books-search-input');
  const countLabel = document.getElementById('books-count-label');
  const resetBtn = document.getElementById('books-reset-btn');
  const emptyState = document.getElementById('books-empty-state');
  const emptyResetBtn = document.getElementById('books-empty-reset');

  const sections = Array.from(logRoot.querySelectorAll('[data-year-section]'));
  const cards = Array.from(logRoot.querySelectorAll('.book-card'));
  const totalCount = cards.length;

  const state = {
    year: 'all',
    q: '',
    lang: '',
    format: '',
    reread: false,
    hasNotes: false,
    minRating: 0
  };

  function normalizeQuery(str) {
    return str
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .trim();
  }

  function hasActiveFilters() {
    return (
      state.year !== 'all' ||
      state.q.length > 0 ||
      state.lang !== '' ||
      state.format !== '' ||
      state.reread ||
      state.hasNotes ||
      state.minRating > 0
    );
  }

  function syncControlsUI() {
    yearButtons.forEach((btn) => {
      const active = btn.dataset.yearFilter === state.year;
      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-pressed', active ? 'true' : 'false');
    });

    chipButtons.forEach((btn) => {
      const key = btn.dataset.filterKey;
      const val = btn.dataset.filterVal;
      let active = false;
      if (key === 'lang') active = state.lang === val;
      else if (key === 'format') active = state.format === val;
      else if (key === 'reread') active = state.reread;
      else if (key === 'hasNotes') active = state.hasNotes;
      else if (key === 'minRating') active = state.minRating === Number(val);

      btn.classList.toggle('is-active', active);
      btn.setAttribute('aria-pressed', active ? 'true' : 'false');
    });

    if (searchInput && searchInput.value !== state.q) {
      searchInput.value = state.q;
    }

    if (resetBtn) {
      resetBtn.hidden = !hasActiveFilters();
    }
  }

  function syncUrl() {
    const params = new URLSearchParams();
    if (state.year !== 'all') params.set('year', state.year);
    if (state.q) params.set('q', state.q);
    if (state.lang) params.set('lang', state.lang);
    if (state.format) params.set('format', state.format);
    if (state.reread) params.set('reread', '1');
    if (state.hasNotes) params.set('notes', '1');
    if (state.minRating > 0) params.set('rating', String(state.minRating));

    const qs = params.toString();
    const newUrl = qs ? `${window.location.pathname}?${qs}${window.location.hash}` : `${window.location.pathname}${window.location.hash}`;
    try {
      window.history.replaceState(null, '', newUrl);
    } catch (_e) {
      // Ignore history errors on file://
    }
  }

  function applyFilters({ updateUrl = true } = {}) {
    const tokens = normalizeQuery(state.q).split(/\s+/).filter(Boolean);
    let visibleTotal = 0;

    sections.forEach((sec) => {
      const secYear = sec.dataset.yearSection;
      const yearMatch = state.year === 'all' || secYear === state.year;
      let visibleInSection = 0;

      const secCards = sec.querySelectorAll('.book-card');
      secCards.forEach((card) => {
        let match = yearMatch;

        if (match && state.lang) {
          match = (card.dataset.lang || '') === state.lang;
        }
        if (match && state.format) {
          match = (card.dataset.format || '') === state.format;
        }
        if (match && state.reread) {
          match = card.dataset.reread === 'true';
        }
        if (match && state.hasNotes) {
          match = card.dataset.hasNotes === 'true';
        }
        if (match && state.minRating > 0) {
          match = Number(card.dataset.rating || '0') >= state.minRating;
        }
        if (match && tokens.length > 0) {
          const hay = card.dataset.search || '';
          for (let i = 0; i < tokens.length; i += 1) {
            if (!hay.includes(tokens[i])) {
              match = false;
              break;
            }
          }
        }

        card.hidden = !match;
        if (match) {
          visibleInSection += 1;
          visibleTotal += 1;
        }
      });

      sec.hidden = visibleInSection === 0;
      const secCountEl = sec.querySelector('[data-year-count]');
      if (secCountEl) {
        secCountEl.textContent = `${visibleInSection} ${visibleInSection === 1 ? 'book' : 'books'}`;
      }
    });

    if (emptyState) {
      emptyState.hidden = visibleTotal > 0;
    }

    if (countLabel) {
      if (hasActiveFilters()) {
        countLabel.innerHTML = `Showing <strong>${visibleTotal}</strong> of <strong>${totalCount}</strong> books`;
      } else {
        countLabel.innerHTML = `Showing all <strong>${totalCount}</strong> books`;
      }
    }

    syncControlsUI();
    if (updateUrl) syncUrl();
  }

  function resetAll() {
    state.year = 'all';
    state.q = '';
    state.lang = '';
    state.format = '';
    state.reread = false;
    state.hasNotes = false;
    state.minRating = 0;
    applyFilters();
  }

  // Event listeners
  yearButtons.forEach((btn) => {
    btn.addEventListener('click', () => {
      const targetYear = btn.dataset.yearFilter;
      state.year = state.year === targetYear && targetYear !== 'all' ? 'all' : targetYear;
      applyFilters();
    });
  });

  chipButtons.forEach((btn) => {
    btn.addEventListener('click', () => {
      const key = btn.dataset.filterKey;
      const val = btn.dataset.filterVal;

      if (key === 'lang') {
        state.lang = state.lang === val ? '' : val;
      } else if (key === 'format') {
        state.format = state.format === val ? '' : val;
      } else if (key === 'reread') {
        state.reread = !state.reread;
      } else if (key === 'hasNotes') {
        state.hasNotes = !state.hasNotes;
      } else if (key === 'minRating') {
        const num = Number(val);
        state.minRating = state.minRating === num ? 0 : num;
      }
      applyFilters();
    });
  });

  if (searchInput) {
    searchInput.addEventListener('input', () => {
      state.q = searchInput.value;
      applyFilters();
    });
  }

  if (resetBtn) resetBtn.addEventListener('click', resetAll);
  if (emptyResetBtn) emptyResetBtn.addEventListener('click', resetAll);

  // Restore state from URL query params
  const initParams = new URLSearchParams(window.location.search);
  if (initParams.has('year')) {
    const yr = initParams.get('year');
    if (yearButtons.some((b) => b.dataset.yearFilter === yr)) state.year = yr;
  }
  if (initParams.has('q')) state.q = initParams.get('q') || '';
  if (initParams.has('lang')) state.lang = (initParams.get('lang') || '').toLowerCase();
  if (initParams.has('format')) state.format = (initParams.get('format') || '').toLowerCase();
  if (initParams.get('reread') === '1') state.reread = true;
  if (initParams.get('notes') === '1') state.hasNotes = true;
  if (initParams.has('rating')) state.minRating = Number(initParams.get('rating')) || 0;

  if (hasActiveFilters()) {
    applyFilters({ updateUrl: false });
  }

  // Ensure direct #hash links to a book or year are visible
  function revealHashTarget() {
    const hash = window.location.hash ? window.location.hash.slice(1) : '';
    if (!hash) return;
    const target = document.getElementById(hash);
    if (target && target.closest('#books-log-root') && (target.hidden || target.closest('[hidden]'))) {
      resetAll();
      requestAnimationFrame(() => target.scrollIntoView({ behavior: 'auto', block: 'start' }));
    }
  }
  window.addEventListener('hashchange', revealHashTarget);
  revealHashTarget();
})();
