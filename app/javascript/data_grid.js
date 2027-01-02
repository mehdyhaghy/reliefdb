// Turns server-rendered tables (table.data-grid) into AG Grid grids (AG Grid Community, MIT,
// loaded from the CDN in the layout), with phone cards, column tools and shared filters.
// Shared grid: server pagination for large result sets; client pagination for catalogs.
// Grid text comes from the page's interface strings (the "js.grid" section of the locale files).
let gridStrings;
function gridText(key, fallback) {
  if (!gridStrings) {
    try { gridStrings = JSON.parse(document.getElementById('ui-strings')?.textContent || '{}').grid || {}; } catch (_) { gridStrings = {}; }
  }
  return typeof gridStrings[key] === 'string' ? gridStrings[key] : fallback;
}
document.addEventListener('DOMContentLoaded', () => {
  if (typeof agGrid === 'undefined') return;
  document.querySelectorAll('table.data-grid').forEach(convertTableToAGGrid);
});
// List search forms keep the list's other filters, read from the address when submitted.
document.addEventListener('submit', event => {
  const form = event.target.closest('form[data-keep-list-params]');
  if (!form) return;
  new URLSearchParams(location.search).forEach((value, key) => {
    if (key === 'page' || form.elements[key]) return;
    const input = document.createElement('input'); input.type = 'hidden'; input.name = key; input.value = value; form.append(input);
  });
});

// Type-to-filter boxes marked data-url-param keep their words in the address: a pause in typing
// adds a history entry, so Back returns to the earlier words; loading or Back fills the box again.
const SEARCH_PAUSE_MS = 700;
let restoringSearch = false;
function restoreSearchBoxes() {
  const params = new URLSearchParams(location.search);
  restoringSearch = true;
  document.querySelectorAll('input[data-url-param]').forEach(input => {
    const value = params.get(input.dataset.urlParam) || '';
    if (input.value === value) return;
    input.value = value;
    input.dispatchEvent(new Event('input', { bubbles: true }));
  });
  restoringSearch = false;
}
document.addEventListener('input', event => {
  const input = event.target.closest('input[data-url-param]');
  if (!input || restoringSearch) return;
  clearTimeout(input.urlTimer);
  input.urlTimer = setTimeout(() => {
    const url = new URL(location.href);
    const value = input.value.trim();
    if (value) url.searchParams.set(input.dataset.urlParam, value); else url.searchParams.delete(input.dataset.urlParam);
    if (url.href !== location.href) history.pushState(null, '', url);
  }, SEARCH_PAUSE_MS);
});
window.addEventListener('load', restoreSearchBoxes);
window.addEventListener('popstate', restoreSearchBoxes);

// The pager's page box: clicking selects its number, so typing "10" over "1" doesn't give "110" (bug bash 261018-010).
document.addEventListener('focusin', event => {
  if (event.target.matches('.ag-paging-panel input[type=number]')) event.target.select();
});

// Rows per page in the pager: 20, 50, 100 or 200, or any number up to 500 typed after "Other…".
// The choice follows the user between lists in this browser tab, like the old site (bug bash 261114-003).
// Server lists show it above the list too, so it can be changed without scrolling down (bug bash 261209-003).
const PAGE_SIZES = [20, 50, 100, 200];
const MAX_PAGE_SIZE = 500;
const PAGE_SIZE_KEY = 'grid-page-size';
function readPageSize() {
  try { const size = Number(sessionStorage.getItem(PAGE_SIZE_KEY)); return Number.isInteger(size) && size >= 1 && size <= MAX_PAGE_SIZE ? size : null; } catch (_) { return null; }
}
function savePageSize(size) { try { sessionStorage.setItem(PAGE_SIZE_KEY, String(size)); } catch (_) {} }

function addPageSizeControl(api, container, target = null) {
  const panel = target || container.querySelector('.ag-paging-panel-content') || container.querySelector('.ag-paging-panel');
  if (!panel) return;
  const box = document.createElement('span'); box.className = 'grid-page-size';
  const label = document.createElement('label'); label.htmlFor = `${container.id}-page-size${target ? '-top' : ''}`; label.textContent = gridText('rows_per_page', 'Rows per page');
  const select = document.createElement('select'); select.id = label.htmlFor;
  const input = document.createElement('input'); input.type = 'number'; input.min = '1'; input.max = String(MAX_PAGE_SIZE);
  input.inputMode = 'numeric'; input.hidden = true; input.setAttribute('aria-label', label.textContent);
  const fill = size => select.replaceChildren(
    ...[...new Set([...PAGE_SIZES, size])].sort((a, b) => a - b).map(n => new Option(String(n), String(n), false, n === size)),
    new Option(gridText('other_page_size', 'Other…'), 'other'));
  // Every control of this list (above and below it) shows the same size.
  container.pageSizeFills ||= [];
  const fills = container.pageSizeFills;
  fills.push(fill);
  const apply = size => { api.setGridOption('paginationPageSize', size); savePageSize(size); fills.forEach(each => { each(size); }); };
  fill(api.paginationGetPageSize());
  select.addEventListener('change', () => {
    if (select.value !== 'other') return apply(Number(select.value));
    select.hidden = true; input.hidden = false; input.value = api.paginationGetPageSize(); input.focus(); input.select();
  });
  // Enter or leaving the box uses the typed number; Escape keeps the current size.
  const finish = (commit, refocus) => {
    if (input.hidden) return;
    const size = Math.round(Number(input.value));
    input.hidden = true; select.hidden = false;
    if (commit && size >= 1) apply(Math.min(size, MAX_PAGE_SIZE)); else fill(api.paginationGetPageSize());
    if (refocus) select.focus();
  };
  input.addEventListener('keydown', event => {
    if (event.key === 'Enter') { event.preventDefault(); finish(true, true); }
    else if (event.key === 'Escape') finish(false, true);
  });
  input.addEventListener('blur', () => finish(true, false));
  box.append(label, select, input);
  if (target) panel.append(box); else panel.prepend(box);
}

// A search box over a small list (data-grid-quick-filter): filters the grid, or the cards on phones.
document.addEventListener('input', event => {
  const input = event.target.closest('input[data-grid-quick-filter]');
  const table = input && document.querySelector('table.data-grid');
  if (!table) return;
  if (table.gridApi) return table.gridApi.setGridOption('quickFilterText', input.value);
  const term = input.value.trim().toLowerCase();
  // Columns marked data-quick-filter="false" are left out of the search (bug bash 261114-001).
  const skip = [...table.querySelectorAll('thead th')].map(header => header.dataset.quickFilter === 'false');
  const text = row => [...row.cells].filter((_, index) => !skip[index]).map(cell => cell.textContent).join(' ').toLowerCase();
  table.querySelectorAll('tbody tr').forEach(row => { row.hidden = !!term && !text(row).includes(term); });
});

// Phones get readable cards built from the server-rendered rows instead of a wide grid.
function showTableAsCards(table) {
  table.classList.add('card-table');
  table.querySelectorAll('tbody td').forEach(cell => {
    if (!cell.textContent.replace(/\u00a0/g, ' ').trim() && !cell.querySelector('a,button,svg,img,input')) cell.classList.add('is-empty');
  });
  for (const pager of document.querySelectorAll('.mobile-pager')) pager.classList.add('is-visible');
  // Keep results on the first screen: the color key starts collapsed on phones.
  document.querySelectorAll('details.facility-type-legend-details').forEach(details => { details.open = false; });
}

// Triangles in the header show there are more columns to the right or left; clicking scrolls to
// them (the left one: bug bash 261016-020).
function addColumnScrollHint(api, container) {
  const scroller = () => container.querySelector('.ag-grid-viewport, .ag-body-horizontal-scroll-viewport');
  const pinnedWidth = side => api.getAllDisplayedColumns().filter(column => column.getPinned() === side).reduce((sum, column) => sum + column.getActualWidth(), 0);
  const hint = (side, arrow, key, fallback) => {
    const button = document.createElement('button'); button.type = 'button'; button.hidden = true;
    button.className = `grid-scroll-hint grid-scroll-hint-${side}`; button.textContent = arrow;
    button.setAttribute('aria-label', gridText(key, fallback)); button.title = gridText(key, fallback);
    button.addEventListener('click', () => {
      const viewport = scroller();
      viewport?.scrollBy({ left: (side === 'right' ? 1 : -1) * viewport.clientWidth * 0.8, behavior: 'smooth' });
    });
    container.append(button);
    return button;
  };
  const right = hint('right', '\u25b6', 'more_columns', 'More columns to the right');
  const left = hint('left', '\u25c0', 'more_columns_left', 'More columns to the left');
  const update = () => {
    const viewport = scroller(); if (!viewport) return;
    right.hidden = viewport.scrollLeft >= viewport.scrollWidth - viewport.clientWidth - 2;
    right.style.right = `${pinnedWidth('right') + 6}px`;
    left.hidden = viewport.scrollLeft <= 2;
    left.style.left = `${pinnedWidth('left') + 6}px`;
  };
  for (const event of ['bodyScroll', 'gridSizeChanged', 'displayedColumnsChanged', 'columnResized', 'firstDataRendered']) api.addEventListener(event, update);
  scroller()?.addEventListener('scroll', update, { passive: true });
  setTimeout(update, 0);
}

// Country, state and city filters follow the user between lists in the same browser tab
// (a tab opened from a link starts with a copy), like the old site's session filters.
const PLACE_FILTERS_KEY = 'grid-place-filters';
const PLACE_FILTER_FIELDS = ['shelters.country', 'shelters.state', 'shelters.town'];
// The lists' place search box (q: city, state, country or name) follows the tab the same way.
const LIST_SEARCH_KEY = 'grid-list-search';
function readListSearch() { try { return sessionStorage.getItem(LIST_SEARCH_KEY) || ''; } catch (_) { return ''; } }
function saveListSearch(term) {
  try { term.trim() ? sessionStorage.setItem(LIST_SEARCH_KEY, term.trim()) : sessionStorage.removeItem(LIST_SEARCH_KEY); } catch (_) {}
}
function readPlaceFilters() { try { return JSON.parse(sessionStorage.getItem(PLACE_FILTERS_KEY) || 'null'); } catch (_) { return null; } }
function savePlaceFilters(model) {
  const place = Object.fromEntries(Object.entries(model || {}).filter(([field]) => PLACE_FILTER_FIELDS.includes(field)));
  try { Object.keys(place).length ? sessionStorage.setItem(PLACE_FILTERS_KEY, JSON.stringify(place)) : sessionStorage.removeItem(PLACE_FILTERS_KEY); } catch (_) {}
}
// The address wins over the tab's memory: a search in it is remembered, and a blank
// grid_filters (the Clear link, Show all) forgets the tab's place filters.
function rememberAddressFilters(table, url) {
  if (table.dataset.listSearch === 'true' && url.searchParams.has('q')) saveListSearch(url.searchParams.get('q'));
  if (url.searchParams.get('grid_filters') === '') savePlaceFilters({});
}

// Chips beside the count (shared/_filter_chips): × removes that filter, "Clear all" removes the
// column filters and the search. The address and the tab's remembered filters change with them.
let focusChipsAfterUpdate = false;
function focusAfterChipChange() {
  const target = document.querySelector('[data-grid-chips] button') || document.querySelector('form.list-search input[type=search]');
  target?.focus();
}
document.addEventListener('click', event => {
  const button = event.target.closest('[data-grid-chips] button');
  const table = button && document.querySelector('table[data-server-grid=true]');
  if (!table) return;
  const { filterKey, param } = button.dataset;
  const clearAll = button.hasAttribute('data-clear-all');
  const api = table.gridApi;
  if (filterKey && api) {
    // The grid updates the address, the tab's place filters, the count and these chips itself.
    const model = api.getFilterModel(); delete model[filterKey];
    focusChipsAfterUpdate = true;
    api.setFilterModel(model);
    return;
  }
  // Phones (cards) and the search reload the list with the new address.
  const url = new URL(location.href);
  url.searchParams.delete('page');
  let model = {};
  try { model = (api ? api.getFilterModel() : JSON.parse(url.searchParams.get('grid_filters') || '{}')) || {}; } catch (_) {}
  if (clearAll) model = {};
  else if (filterKey) delete model[filterKey];
  if (Object.keys(model).length) url.searchParams.set('grid_filters', JSON.stringify(model)); else url.searchParams.delete('grid_filters');
  savePlaceFilters(model);
  if (clearAll || param === 'q') { url.searchParams.delete('q'); saveListSearch(''); }
  location.assign(url);
});

// "Columns" (show/hide) and "Reset" above a list. Column choices, order and widths are
// remembered in this browser tab; Reset also clears the list's sorting and filters.
function addColumnTools(api, container, table) {
  const key = `grid-columns:${table.dataset.gridKey || location.pathname}`;
  const read = () => { try { return JSON.parse(sessionStorage.getItem(key) || 'null'); } catch (_) { return null; } };
  const saved = read();
  if (Array.isArray(saved)) api.applyColumnState({ state: saved, applyOrder: true });
  const save = () => {
    const state = api.getColumnState().map(({ colId, hide, width }) => ({ colId, hide, width }));
    try { sessionStorage.setItem(key, JSON.stringify(state)); } catch (_) {}
  };
  const tools = document.createElement('div'); tools.className = 'grid-tools';
  const menu = document.createElement('details'); menu.className = 'grid-columns-menu';
  const summary = document.createElement('summary'); summary.className = 'btn btn-secondary'; summary.textContent = gridText('columns', 'Columns');
  const list = document.createElement('div'); list.className = 'grid-columns-list';
  const columns = api.getColumns().filter(column => column.getColId() !== 'record_number' && !column.getColDef().lockPinned);
  const boxes = columns.map(column => {
    const label = document.createElement('label');
    const box = document.createElement('input'); box.type = 'checkbox'; box.checked = column.isVisible();
    box.addEventListener('change', () => { api.setColumnsVisible([column.getColId()], box.checked); save(); });
    label.append(box, ` ${column.getColDef().headerName}`); list.append(label);
    return [column, box];
  });
  menu.append(summary, list);
  const reset = document.createElement('button'); reset.type = 'button'; reset.className = 'btn btn-secondary';
  reset.textContent = gridText('reset', 'Reset'); reset.title = gridText('reset_title', 'Clear sorting, filters and column changes');
  reset.addEventListener('click', () => { try { sessionStorage.removeItem(key); sessionStorage.removeItem(PLACE_FILTERS_KEY); sessionStorage.removeItem(LIST_SEARCH_KEY); sessionStorage.removeItem(viewKey(table)); } catch (_) {} location.href = location.pathname; });
  // A list's help line, when it has one, sits at the left of Columns and Reset.
  if (table.dataset.gridHelp) {
    const help = document.createElement('p'); help.className = 'grid-help'; help.textContent = table.dataset.gridHelp;
    tools.append(help);
  }
  addPageSizeControl(api, container, tools);
  tools.append(menu, reset);
  container.before(tools);
  api.addEventListener('columnVisible', () => boxes.forEach(([column, box]) => { box.checked = column.isVisible(); }));
  api.addEventListener('columnMoved', event => { if (event.finished) save(); });
  api.addEventListener('columnResized', event => { if (event.finished && event.source === 'uiColumnResized') save(); });
}

// A list keeps its place in this browser tab: sort, page, scroll position and the facility last
// opened from it. Coming back with Back, a reload, or after Chrome reloads a sleeping tab shows the
// same rows with that facility marked (bug bash 261116-002). Kept in sessionStorage, in this tab only.
const VIEW_KEY = 'grid-view:';
function viewKey(table) {
  const url = new URL(location.href);
  for (const key of ['page', 'linesperpage']) url.searchParams.delete(key);
  url.searchParams.sort();
  return `${VIEW_KEY}${table.dataset.gridKey || ''}:${url.pathname}?${url.searchParams}`;
}
function readView(table) { try { return JSON.parse(sessionStorage.getItem(viewKey(table)) || 'null'); } catch (_) { return null; } }
// Only when coming back to the page; a list opened from a link starts fresh.
function returningToList() {
  if (document.wasDiscarded) return true;
  const type = performance.getEntriesByType?.('navigation')[0]?.type;
  return type === 'reload' || type === 'back_forward';
}
const facilityId = url => { try { return new URL(url, location.href).pathname.match(/\/shelters\/(\d+)/)?.[1] || null; } catch (_) { return null; } };

function rememberView(api, container, table, server, saved) {
  const view = { ...(saved || {}) };
  let restoring = !!saved;
  const save = () => { if (!restoring) try { sessionStorage.setItem(viewKey(table), JSON.stringify(view)); } catch (_) {} };
  api.addEventListener('sortChanged', () => {
    view.sort = api.getColumnState().filter(column => column.sort).map(({ colId, sort, sortIndex }) => ({ colId, sort, sortIndex }));
    save();
  });
  api.addEventListener('paginationChanged', event => { if (event.newPage) { view.page = api.paginationGetCurrentPage(); save(); } });
  if (!server) api.addEventListener('filterChanged', () => { view.filter = api.getFilterModel(); save(); });
  if (!server) api.addEventListener('bodyScroll', () => { view.firstRow = api.getFirstDisplayedRowIndex(); save(); });
  let scrollTimer;
  window.addEventListener('scroll', () => { clearTimeout(scrollTimer); scrollTimer = setTimeout(() => { view.scrollY = Math.round(window.scrollY); save(); }, 200); }, { passive: true });
  // Opening a facility by click, middle click, Ctrl/Cmd+click or the right-click menu marks it.
  const opened = url => {
    const id = facilityId(url);
    if (!id) return;
    view.opened = id; table.openedFacility = id; view.scrollY = Math.round(window.scrollY); restoring = false; save();
    api.redrawRows();
  };
  for (const type of ['click', 'auxclick', 'contextmenu']) container.addEventListener(type, event => {
    const link = event.target.closest('a[href]');
    if (link) opened(link.href);
  });
  api.addEventListener('rowClicked', event => { if (!event.event?.target.closest('a,button,input,select,textarea') && event.data?._showUrl) opened(event.data._showUrl); });
  window.addEventListener('pagehide', () => { view.scrollY = Math.round(window.scrollY); restoring = false; save(); });
  if (!saved) return;

  // Back to the saved page, then to the marked facility, or else to where the page was scrolled.
  if ('scrollRestoration' in history) history.scrollRestoration = 'manual';
  const deadline = Date.now() + 6000;
  const place = () => {
    if (!restoring) return;
    if (saved.page && api.paginationGetCurrentPage() !== saved.page && saved.page < api.paginationGetTotalPages()) { api.paginationGoToPage(saved.page); return; }
    let node = null;
    api.forEachNode(row => { if (!node && saved.opened && row.data && facilityId(row.data._showUrl) === saved.opened) node = row; });
    const loaded = (() => { let any = false; api.forEachNode(row => { if (row.data && row.rowIndex >= api.paginationGetCurrentPage() * api.paginationGetPageSize()) any = true; }); return any; })();
    if (!loaded && Date.now() < deadline) return;
    if (typeof saved.scrollY === 'number') window.scrollTo(0, saved.scrollY);
    if (node) {
      if (server) requestAnimationFrame(() => container.querySelector(`.ag-row[row-index="${node.rowIndex}"]`)?.scrollIntoView({ block: 'center' }));
      else api.ensureNodeVisible(node, 'middle');
    } else if (!server && typeof saved.firstRow === 'number') api.ensureIndexVisible(saved.firstRow, 'top');
    restoring = false;
  };
  for (const type of ['firstDataRendered', 'modelUpdated', 'paginationChanged']) api.addEventListener(type, () => setTimeout(place, 0));
  setTimeout(() => { restoring = false; }, 6500);
}

// Phones show cards, not the grid: a list opened without filters reloads once with the tab's
// place search and place filters, so they follow the visitor there too (bug bash 261011-20).
function carryTabFiltersToCards(table) {
  if (table.dataset.serverGrid !== 'true') return false;
  const url = new URL(location.href);
  if (url.searchParams.has('grid_filters') || url.searchParams.has('q')) {
    rememberAddressFilters(table, url);
    return false;
  }
  const keys = [...table.querySelectorAll('thead th')].map(header => header.dataset.filterKey).filter(Boolean);
  const place = readPlaceFilters();
  const search = table.dataset.listSearch === 'true' ? readListSearch() : '';
  let changed = false;
  if (search) { url.searchParams.set('q', search); changed = true; }
  if (place && Object.keys(place).length && Object.keys(place).every(field => keys.includes(field))) { url.searchParams.set('grid_filters', JSON.stringify(place)); changed = true; }
  if (changed) location.replace(url);
  return changed;
}

function convertTableToAGGrid(table, index) {
  if (window.matchMedia('(max-width: 700px)').matches && table.matches('.server-results, [data-server-grid=true], .data-grid')) {
    if (carryTabFiltersToCards(table)) return;
    showTableAsCards(table); return;
  }
  const headers = [...table.querySelectorAll('thead th')];
  const sourceRows = [...table.querySelectorAll('tbody tr')].filter(row => row.querySelector('td'));
  if (!headers.length || sourceRows.some(row => row.cells.length !== headers.length)) return;
  const server = table.dataset.serverGrid === 'true';
  const parseRows = rows => rows.map(row => {
    const data = { _cells: [], _showUrl: row.querySelector('td:first-child a')?.href, _rowColor: row.style.backgroundColor };
    [...row.cells].forEach((cell, index) => {
      const text = cell.textContent.trim();
      data[`column_${index}`] = /^-?\d+(\.\d+)?$/.test(text) ? Number(text) : text;
      const content = document.createElement('div'); content.className = 'grid-cell-content';
      for (const node of cell.childNodes) content.appendChild(node.cloneNode(true));
      for (const node of content.querySelectorAll('[id]')) node.removeAttribute('id');
      data._cells.push(content);
    });
    return data;
  });
  const sortFields = headers.map(header => {
    const link = header.querySelector('a[href]');
    return link ? new URL(link.href).searchParams.get('sort')?.replace(/ (ASC|DESC)$/i, '') : null;
  });
  const filterKeys = headers.map(header => header.dataset.filterKey);
  // Facility-name columns: the Name filter key, or cells that link to a facility page.
  const nameColumn = index => /shelters\.name/.test(filterKeys[index] || '') ||
    sourceRows.some(row => row.cells[index]?.querySelector('a[href*="/shelters/"]'));
  // Wordy columns wrap onto two lines instead of taking extra width.
  const wrapColumn = index => nameColumn(index) || /shelters\.(organization|address|town)|items\.name/.test(filterKeys[index] || '');
  // Columns with short values are only as wide as their heading (its longest word, the filter icon
  // and the padding), so Item and the names get the space (bug bash 261215-001).
  const shortColumn = index => server && /shelters\.(country|state|updated_at|cond_updated_at)|conditions\.(updated_at|qty_needed|surplus_individual|urgency)/.test(filterKeys[index] || '');
  const headingWidth = title => {
    const context = document.createElement('canvas').getContext('2d');
    context.font = `600 14px ${getComputedStyle(document.body).fontFamily}`;
    return Math.max(72, Math.ceil(Math.max(...title.split(/\s+/).map(word => context.measureText(word).width))) + 44);
  };
  // Small tables (all rows on the page) size each column by its typical text length.
  const textLength = index => sourceRows.length ? sourceRows.reduce((sum, row) => sum + (row.cells[index]?.textContent.trim().length || 0), 0) / sourceRows.length : 10;
  const columns = headers.map((header, index) => {
    const title = header.textContent.trim() || gridText('actions', 'Actions');
    const actions = /actions?/i.test(title) || title === gridText('actions', 'Actions') || header.classList.contains('no-sort') || header.classList.contains('tblaction');
    return { headerName: title, field: `column_${index}`, colId: filterKeys[index] || `column_${index}`,
      sortable: !actions && header.dataset.sortable !== 'false' && (!server || !!sortFields[index]), filter: actions || header.dataset.filter === 'false' ? false : /conditions\.(qty_needed|surplus_individual)/.test(filterKeys[index] || '') ? 'agNumberColumnFilter' : 'agTextColumnFilter',
      suppressHeaderFilterButton: false, cellDataType: false, filterParams: {buttons:['reset','apply'], closeOnApply:true, maxNumConditions:2},
      pinned: actions ? 'right' : undefined, lockPinned: actions,
      // Narrow starting widths so every column fits on screen; drag a header edge to widen one.
      // The facility/organization name gets the most room so it stays readable.
      resizable: true, flex: actions || shortColumn(index) ? undefined : nameColumn(index) ? 3 : server ? (/items\.name/.test(filterKeys[index] || '') ? 2 : 1) : Math.min(3, Math.max(1, Math.round(textLength(index) / 12))), width: actions ? 112 : shortColumn(index) ? headingWidth(title) : undefined,
      minWidth: actions ? 104 : shortColumn(index) ? 60 : nameColumn(index) ? 260 /* fewer lines per name: bug bash 261204-001 */ : !server ? Math.min(240, Math.max(100, Math.round(textLength(index) * 6))) : /items.name|categories.name/.test(filterKeys[index] || '') ? 200 : 100,
      tooltipField: `column_${index}`,
      getQuickFilterText: header.dataset.quickFilter === 'false' ? () => '' : undefined,
      wrapText: !server || wrapColumn(index), autoHeight: !server, headerTooltip: title, wrapHeaderText: server,
      cellClass: wrapColumn(index) ? 'grid-name-cell' : undefined,
      hide: header.dataset.hidden === 'true' || actions && sourceRows.length > 0 && sourceRows.every(row => !row.cells[index].textContent.trim() && !row.cells[index].querySelector('a,button,input,svg')),
      cellRenderer: params => params.data?._cells[index]?.cloneNode(true) || document.createTextNode(!params.data && index === 0 ? gridText('loading', 'Loading…') : '') };
  });
  columns.unshift({headerName:'#', colId:'record_number', width:64, minWidth:64, maxWidth:64, pinned:'left', sortable:false, filter:false, valueGetter: params => params.node.rowIndex + 1});
  const container = document.createElement('div'); container.id = `ag-grid-${index}`;
  container.className = 'ag-theme-material results-grid';
  // Tall enough for a page of rows, up to the window height, so no blank space is left below it.
  // Server lists grow to show every row of the page, so the page scrolls rather than a small
  // window inside it (bug bash 261011-99); small catalog lists fit the screen.
  const total = Number(table.dataset.total || sourceRows.length);
  const pageSize = readPageSize() || 100;
  const neededHeight = Math.min(total, pageSize) * 56 + 110;
  container.style.height = server ? `${Math.max(260, neededHeight)}px`
    : `${Math.max(260, Math.min(neededHeight, Math.max(560, window.innerHeight - 120)))}px`;
  table.insertAdjacentElement('afterend', container);
  const error = document.createElement('p'); error.className = 'grid-load-error'; error.hidden = true;
  error.setAttribute('role','alert');
  const retry = document.createElement('button'); retry.type='button'; retry.className='btn btn-secondary'; retry.textContent=gridText('retry', 'Retry');
  error.append(`${gridText('load_error', 'Results could not be loaded.')} `,retry); container.after(error);
  let api;
  let restoringFilters = false;
  const savedView = returningToList() ? readView(table) : null;
  const gridOptions = {
    theme: 'legacy', localeText: gridStrings.ag || {}, columnDefs: columns, pagination:true,
    paginationPageSize: pageSize, paginationPageSizeSelector: false,
    rowHeight:56, headerHeight:48,
    getRowStyle: params => params.data?._rowColor ? {background: params.data._rowColor} : undefined,
    rowClassRules: { 'grid-row-opened': params => !!params.data && facilityId(params.data._showUrl) === (table.openedFacility ?? savedView?.opened) },
    onFilterChanged: event => {
      if (!server) return;
      const url = new URL(location.href);
      const model = event.api.getFilterModel();
      if (Object.keys(model).length) url.searchParams.set('grid_filters',JSON.stringify(model));
      else url.searchParams.delete('grid_filters');
      url.searchParams.delete('page');
      // A new filter is a history entry, so Back returns to the previous one (not while Back restores it).
      if (restoringFilters || url.href === location.href) history.replaceState(null,'',url);
      else history.pushState(null,'',url);
      if (filterKeys.some(key => PLACE_FILTER_FIELDS.includes(key))) savePlaceFilters(model);
      // The small map over the list follows the new filters.
      document.dispatchEvent(new CustomEvent('grid:filtered'));
      event.api.paginationGoToFirstPage();
    },
    onRowClicked: event => {
      if (!event.event?.target.closest('a,button,input,select,textarea') && event.data?._showUrl) window.location.href=event.data._showUrl;
    }
  };
  if (server) {
    try {
      const url = new URL(location.href);
      let model = JSON.parse(url.searchParams.get('grid_filters') || '{}');
      const openedPlain = !url.searchParams.has('grid_filters') && !url.searchParams.has('q');
      // A list opened without filters in its address picks up the tab's place search and filters.
      rememberAddressFilters(table, url);
      if (table.dataset.listSearch === 'true') {
        if (openedPlain && readListSearch()) {
          // Reload once with the search, so the page shows it (search box, "Showing" line, Clear).
          url.searchParams.set('q', readListSearch());
          location.replace(url);
          return;
        }
      }
      const place = readPlaceFilters();
      if (!url.searchParams.has('grid_filters') && place && Object.keys(place).every(field => filterKeys.includes(field))) {
        model = place; url.searchParams.set('grid_filters', JSON.stringify(model)); history.replaceState(null, '', url);
      }
      gridOptions.initialState = {filter:{filterModel:model}};
    } catch (_) {}
    gridOptions.rowModelType='infinite'; gridOptions.cacheBlockSize=100; gridOptions.maxBlocksInCache=7; // a page of up to 500 rows can span 6 blocks
    gridOptions.datasource={ getRows: async params => {
      const url=new URL(window.location.href);
      url.searchParams.set('page',String(Math.floor(params.startRow/100)+1)); url.searchParams.set('linesperpage','100');
      url.searchParams.set('grid_filters',JSON.stringify(params.filterModel || {}));
      const order=params.sortModel.map(sort=>{
        const field=sortFields[filterKeys.indexOf(sort.colId)]; return field ? `${field} ${sort.sort.toUpperCase()}` : null;
      }).filter(Boolean);
      if(order.length) url.searchParams.set('sort',order.join(','));
      try {
        const response=await fetch(url,{headers:{'X-Requested-With':'XMLHttpRequest'}});
        if(!response.ok) throw new Error('Request failed');
        const doc=new DOMParser().parseFromString(await response.text(),'text/html');
        const fetched=doc.querySelector('table[data-server-grid=true]');
        if(!fetched) throw new Error('Missing results');
        const rows=[...fetched.querySelectorAll('tbody tr')].filter(row=>row.cells.length===headers.length);
        params.successCallback(parseRows(rows),Number(fetched.dataset.total)); error.hidden=true;
        const countLine = table.previousElementSibling?.matches('[data-grid-count]') ? table.previousElementSibling : null;
        if (countLine) {
          const count = Number(fetched.dataset.total);
          const lang = document.documentElement.lang || 'en';
          const form = new Intl.PluralRules(lang).select(count) === 'one' ? countLine.dataset.one : countLine.dataset.other;
          const countText = form.replace('%{count}', count.toLocaleString(lang));
          (countLine.querySelector('[data-grid-count-text]') || countLine).textContent = countText;
          // A copy of the count elsewhere on the page, such as the Facilities intro line.
          for (const mirror of document.querySelectorAll('[data-grid-count-mirror]')) mirror.textContent = countText;
        }
        const itemFilters = document.getElementById('condition-item-filters');
        const fetchedFilters = doc.getElementById('condition-item-filters');
        if (JSON.stringify(params.filterModel || {}) === JSON.stringify(api.getFilterModel())) {
          if (itemFilters && fetchedFilters) itemFilters.innerHTML = fetchedFilters.innerHTML;
          const heading = document.getElementById('conditions-grid-title');
          const fetchedHeading = doc.getElementById('conditions-grid-title');
          if (heading && fetchedHeading) heading.textContent = fetchedHeading.textContent;
          // The filter chips and the Clear link follow the grid's filters.
          const chips = document.querySelector('[data-grid-chips]');
          const fetchedChips = doc.querySelector('[data-grid-chips]');
          if (chips && fetchedChips) chips.innerHTML = fetchedChips.innerHTML;
          const clear = document.getElementById('list-clear');
          const fetchedClear = doc.getElementById('list-clear');
          if (clear && fetchedClear) clear.hidden = fetchedClear.hidden;
          if (focusChipsAfterUpdate) { focusChipsAfterUpdate = false; focusAfterChipChange(); }
        }
      } catch (_) { params.failCallback(); error.hidden=false; }
    }};
  } else {
    gridOptions.rowData=parseRows(sourceRows);
    if (savedView?.filter) gridOptions.initialState = { ...(gridOptions.initialState || {}), filter: { filterModel: savedView.filter } };
  }
  if (savedView?.sort?.length) gridOptions.initialState = { ...(gridOptions.initialState || {}), sort: { sortModel: [...savedView.sort].sort((a, b) => (a.sortIndex ?? 0) - (b.sortIndex ?? 0)).map(({ colId, sort }) => ({ colId, sort })) } };
  try {
    api=agGrid.createGrid(container,gridOptions); table.hidden=true; table.gridApi=api;
    retry.addEventListener('click',()=>api.purgeInfiniteCache());
    addColumnScrollHint(api, container);
    addPageSizeControl(api, container);
    if (server) {
      // Keep the list as tall as the rows on the current page (page size, last page, filtering).
      const fitHeight = () => {
        const size = api.paginationGetPageSize();
        const rows = Math.min(size, Math.max(1, api.paginationGetRowCount() - api.paginationGetCurrentPage() * size));
        container.style.height = `${Math.max(260, rows * 56 + 110)}px`;
      };
      for (const event of ['paginationChanged', 'modelUpdated']) api.addEventListener(event, fitHeight);
    }
    if (server) addColumnTools(api, container, table);
    rememberView(api, container, table, server, savedView);
    // Back and Forward between filters on this page: show the filters from the address again.
    if (server) window.addEventListener('popstate', () => {
      let model = {};
      try { model = JSON.parse(new URL(location.href).searchParams.get('grid_filters') || '{}'); } catch (_) {}
      restoringFilters = true;
      api.setFilterModel(model);
      setTimeout(() => { restoringFilters = false; }, 0);
      api.paginationGoToFirstPage();
    });
    // The Excel download, Save This Search and View on map follow the grid: its column filters (kept in the address) and its sort.
    if (server) for (const link of document.querySelectorAll('a[data-grid-export], a[data-grid-save], a[data-grid-map]')) link.addEventListener('click', () => {
      const target = new URL(link.href);
      const keep = ['from', 'from_list'].filter(key => target.searchParams.has(key)).map(key => [key, target.searchParams.get(key)]);
      target.search = location.search;
      for (const [key, value] of keep) target.searchParams.set(key, value);
      target.searchParams.delete('page'); target.searchParams.delete('linesperpage');
      const order = api.getColumnState().filter(column => column.sort).sort((a, b) => (a.sortIndex ?? 0) - (b.sortIndex ?? 0))
        .map(column => { const field = sortFields[filterKeys.indexOf(column.colId)]; return field ? `${field} ${column.sort.toUpperCase()}` : null; }).filter(Boolean);
      if (order.length) target.searchParams.set('sort', order.join(','));
      link.href = target.toString();
    });
    if (server && filterKeys.includes('categories.name')) {
      // The item filter (item-filter Stimulus controller) reloads the page itself.
      document.querySelectorAll('.quick-find-link').forEach(link => {
        const target = new URL(link.href);
        if (!/^(\/(es|fr|pt-br))?\/conditions\//.test(target.pathname)) return;
        link.addEventListener('click', event => {
          if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
          event.preventDefault();
          history.pushState(null,'',target);
          api.setFilterModel(JSON.parse(target.searchParams.get('grid_filters') || '{}'));
          api.paginationGoToFirstPage();
          api.purgeInfiniteCache();
        });
      });
    }

    return api;
  } catch (_) { container.remove(); error.remove(); table.hidden=false; }
}
