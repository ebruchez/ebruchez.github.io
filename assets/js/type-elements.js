(() => {
  'use strict';

  const root = document.getElementById('tw-elements-tabs');
  if (!root) return;

  const tabs = Array.from(root.querySelectorAll('[role="tab"]'));
  const panels = Array.from(root.querySelectorAll('[role="tabpanel"]'));
  const srStatus = document.getElementById('tw-elements-sr-status');
  const collator = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' });
  const supportsInvoker = 'commandForElement' in HTMLButtonElement.prototype;

  const TAB_META = {
    selectric: { unitSingular: 'marking', unitPlural: 'markings', physSingular: 'element', physPlural: 'elements' },
    composer: { unitSingular: 'font', unitPlural: 'fonts', physSingular: 'element', physPlural: 'elements' },
    shuttles: { unitSingular: 'style', unitPlural: 'styles', physSingular: 'shuttle', physPlural: 'shuttles' }
  };

  let activeTab = 'selectric';

  function setPanelHidden(panel, shouldHide) {
    if (!shouldHide) {
      panel.hidden = false;
    } else {
      panel.setAttribute('hidden', 'until-found');
    }
  }

  function selectTab(tabId, { focus = false, syncUrl = true } = {}) {
    if (!TAB_META[tabId]) return;
    activeTab = tabId;

    tabs.forEach((tab) => {
      const selected = tab.dataset.tab === tabId;
      tab.setAttribute('aria-selected', selected ? 'true' : 'false');
      tab.tabIndex = selected ? 0 : -1;
      if (selected) {
        if (focus) tab.focus();
        tab.scrollIntoView({ block: 'nearest', inline: 'nearest' });
      }
    });

    panels.forEach((panel) => {
      setPanelHidden(panel, panel.dataset.panel !== tabId);
    });

    if (syncUrl) syncQueryParams();
  }

  function applyPanelFilters(panel) {
    const tabId = panel.dataset.panel;
    const meta = TAB_META[tabId];
    const controls = panel.querySelector('[data-controls]');
    const tbody = panel.querySelector('tbody');
    if (!controls || !tbody) return;

    const rows = Array.from(tbody.rows);
    const qInput = controls.querySelector('[data-filter="q"]');
    const query = (qInput ? qInput.value : '').trim().toLowerCase();
    const tokens = query ? query.split(/\s+/) : [];

    const selects = Array.from(controls.querySelectorAll('select[data-filter]'));
    const showMissingBox = controls.querySelector('input[data-filter="show_missing"]');
    const includeMissing = Boolean(showMissingBox && showMissingBox.checked);

    let visibleRows = 0;
    let totalRowsInScope = 0;
    let visiblePhysical = 0;

    rows.forEach((row) => {
      const isOwned = row.dataset.owned !== 'false';
      const inOwnershipScope = tabId !== 'composer' || isOwned || includeMissing;
      if (inOwnershipScope) totalRowsInScope += 1;

      let match = inOwnershipScope;

      if (match) {
        for (const sel of selects) {
          const val = sel.value;
          if (!val) continue;
          const key = sel.dataset.filter;
          if ((row.dataset[key] || '') !== val) {
            match = false;
            break;
          }
        }
      }

      if (match && tokens.length > 0) {
        const hay = row.dataset.search || '';
        for (const tok of tokens) {
          if (!hay.includes(tok)) {
            match = false;
            break;
          }
        }
      }

      row.hidden = !match;
      if (match) {
        visibleRows += 1;
        visiblePhysical += parseInt(row.dataset.qty || '0', 10);
      }
    });

    const hasActiveFilters = Boolean(
      query ||
      includeMissing ||
      selects.some((s) => Boolean(s.value))
    );

    const countEl = controls.querySelector('[data-count-label]');
    if (countEl) {
      const unitWord = visibleRows === 1 ? meta.unitSingular : meta.unitPlural;
      const physWord = visiblePhysical === 1 ? meta.physSingular : meta.physPlural;
      if (query || selects.some((s) => Boolean(s.value))) {
        countEl.textContent = `Showing ${visibleRows} of ${totalRowsInScope} ${meta.unitPlural} (${visiblePhysical} ${physWord})`;
      } else {
        countEl.textContent = `Showing ${visibleRows} ${unitWord} (${visiblePhysical} ${physWord})`;
      }
    }

    const resetBtn = controls.querySelector('[data-reset]');
    if (resetBtn) resetBtn.hidden = !hasActiveFilters;

    const emptyEl = panel.querySelector('[data-empty]');
    if (emptyEl) emptyEl.hidden = visibleRows > 0;
  }

  function reorderRows(tbody, orderedRows) {
    if (typeof tbody.moveBefore === 'function') {
      for (const row of orderedRows) tbody.moveBefore(row, null);
    } else {
      const frag = document.createDocumentFragment();
      for (const row of orderedRows) frag.appendChild(row);
      tbody.appendChild(frag);
    }
  }

  function sortTableByButton(table, button) {
    const th = button.closest('th');
    const tbody = table.tBodies[0];
    if (!th || !tbody) return;

    const direction = th.getAttribute('aria-sort') === 'ascending' ? 'descending' : 'ascending';
    for (const header of table.tHead.rows[0].cells) {
      header.removeAttribute('aria-sort');
    }
    th.setAttribute('aria-sort', direction);

    const colIdx = th.cellIndex;
    const isNum = th.dataset.type === 'number';
    const factor = direction === 'ascending' ? 1 : -1;

    const decorated = Array.from(tbody.rows).map((row) => {
      const cell = row.cells[colIdx];
      const raw = cell ? (cell.dataset.value ?? cell.textContent.trim()) : '';
      return {
        row,
        num: isNum ? parseFloat(raw) : 0,
        str: raw
      };
    });

    decorated.sort((a, b) => {
      if (isNum) {
        const na = Number.isNaN(a.num) ? 99999 : a.num;
        const nb = Number.isNaN(b.num) ? 99999 : b.num;
        // Keep missing/unknown sentinel 999+ at bottom on ascending
        if (na !== nb) return factor * (na - nb);
        return collator.compare(a.row.cells[0].textContent.trim(), b.row.cells[0].textContent.trim());
      }
      return factor * collator.compare(a.str, b.str);
    });

    const ordered = decorated.map((d) => d.row);
    reorderRows(tbody, ordered);

    const visibleCount = ordered.filter((r) => !r.hidden).length;
    if (srStatus) {
      srStatus.textContent = `Sorted by ${button.textContent.trim()}, ${direction}, ${visibleCount} rows shown`;
    }
  }

  function syncQueryParams() {
    const params = new URLSearchParams();
    if (activeTab !== 'selectric') params.set('tab', activeTab);

    const activePanel = panels.find((p) => p.dataset.panel === activeTab);
    if (activePanel) {
      const qInput = activePanel.querySelector('[data-filter="q"]');
      if (qInput && qInput.value.trim()) params.set('q', qInput.value.trim());
    }

    const qs = params.toString();
    const newUrl = qs ? `${window.location.pathname}?${qs}` : window.location.pathname;
    window.history.replaceState(null, '', newUrl);
  }

  function initFromUrl() {
    const params = new URLSearchParams(window.location.search);
    const hash = window.location.hash.replace(/^#/, '').toLowerCase();
    const requestedTab = params.get('tab') || (TAB_META[hash] ? hash : null);
    if (requestedTab && TAB_META[requestedTab]) {
      selectTab(requestedTab, { focus: false, syncUrl: false });
    }

    if (params.has('q')) {
      const activePanel = panels.find((p) => p.dataset.panel === activeTab);
      const qInput = activePanel && activePanel.querySelector('[data-filter="q"]');
      if (qInput) qInput.value = params.get('q');
    }
  }

  // Wire tab clicks and keyboard navigation (selection follows focus)
  tabs.forEach((tab, idx) => {
    tab.addEventListener('click', () => {
      selectTab(tab.dataset.tab, { focus: false, syncUrl: true });
    });

    tab.addEventListener('keydown', (e) => {
      let nextIdx = null;
      if (e.key === 'ArrowRight') nextIdx = (idx + 1) % tabs.length;
      else if (e.key === 'ArrowLeft') nextIdx = (idx - 1 + tabs.length) % tabs.length;
      else if (e.key === 'Home') nextIdx = 0;
      else if (e.key === 'End') nextIdx = tabs.length - 1;

      if (nextIdx !== null) {
        e.preventDefault();
        selectTab(tabs[nextIdx].dataset.tab, { focus: true, syncUrl: true });
      }
    });
  });

  // Wire panel filters, reset buttons, beforematch (Find-in-Page), and sortable tables
  panels.forEach((panel) => {
    panel.addEventListener('beforematch', () => {
      selectTab(panel.dataset.panel, { focus: false, syncUrl: true });
    });

    const controls = panel.querySelector('[data-controls]');
    if (controls) {
      const qInput = controls.querySelector('[data-filter="q"]');
      if (qInput) {
        qInput.addEventListener('input', () => {
          applyPanelFilters(panel);
          syncQueryParams();
        });
      }

      controls.querySelectorAll('select[data-filter], input[type="checkbox"][data-filter]').forEach((el) => {
        el.addEventListener('change', () => {
          applyPanelFilters(panel);
        });
      });

      const resetBtn = controls.querySelector('[data-reset]');
      if (resetBtn) {
        resetBtn.addEventListener('click', () => {
          if (qInput) qInput.value = '';
          controls.querySelectorAll('select[data-filter]').forEach((s) => { s.value = ''; });
          controls.querySelectorAll('input[type="checkbox"][data-filter]').forEach((c) => { c.checked = false; });
          applyPanelFilters(panel);
          syncQueryParams();
        });
      }
    }

    const table = panel.querySelector('table.tw-elements-table');
    if (table) {
      table.addEventListener('command', (event) => {
        if (event.command === '--sort' && event.source) {
          sortTableByButton(table, event.source);
        }
      });

      if (!supportsInvoker && table.tHead) {
        for (const button of table.tHead.querySelectorAll('button[command="--sort"]')) {
          button.addEventListener('click', () => sortTableByButton(table, button));
        }
      }
    }
  });

  initFromUrl();
  panels.forEach((panel) => applyPanelFilters(panel));
})();
