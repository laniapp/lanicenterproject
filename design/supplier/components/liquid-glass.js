/*
 * Lani Center supplier design-kit interactions.
 * Enhances static HTML with animated liquid-glass surfaces and accessible
 * custom select popovers while preserving the native select for form state.
 */
(() => {
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const surfaceSelector = [
    '.panel',
    '.stat-card',
    '.demo',
    '.compact-card',
    '.nav-card',
    '.screen-card',
    '.route-card',
    '.modal',
    '.dialog',
    '.drawer',
    '.sheet',
    '.popover',
    '.toast',
    '.store-switch',
    '.profile-button',
    '.icon-btn',
    '.btn',
  ].join(',');

  let openSelect = null;
  let uid = 0;

  function menuFor(wrapper) {
    return document.getElementById(wrapper.dataset.menuId);
  }

  function optionsFor(wrapper) {
    return [...menuFor(wrapper).querySelectorAll('.liquid-select-option:not([aria-disabled="true"])')];
  }

  function addAmbientLight() {
    if (document.querySelector('.liquid-ambient')) return;
    const ambient = document.createElement('div');
    ambient.className = 'liquid-ambient';
    ambient.setAttribute('aria-hidden', 'true');
    ambient.innerHTML = '<i></i><i></i><i></i>';
    document.body.prepend(ambient);
  }

  function enhanceGlassSurface(surface) {
    if (surface.dataset.liquidReady) return;
    surface.dataset.liquidReady = 'true';
    surface.classList.add('liquid-glass');

    if (reduceMotion.matches) return;

    let frame = 0;
    surface.addEventListener('pointermove', (event) => {
      if (event.pointerType === 'touch') return;
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const rect = surface.getBoundingClientRect();
        const x = Math.max(0, Math.min(1, (event.clientX - rect.left) / rect.width));
        const y = Math.max(0, Math.min(1, (event.clientY - rect.top) / rect.height));
        surface.style.setProperty('--glass-x', `${(x * 100).toFixed(1)}%`);
        surface.style.setProperty('--glass-y', `${(y * 100).toFixed(1)}%`);

        if (!surface.matches('.btn, .icon-btn')) {
          surface.style.setProperty('--glass-rx', `${((0.5 - y) * 1.25).toFixed(2)}deg`);
          surface.style.setProperty('--glass-ry', `${((x - 0.5) * 1.25).toFixed(2)}deg`);
        }
      });
    });

    surface.addEventListener('pointerleave', () => {
      surface.style.setProperty('--glass-x', '50%');
      surface.style.setProperty('--glass-y', '0%');
      surface.style.setProperty('--glass-rx', '0deg');
      surface.style.setProperty('--glass-ry', '0deg');
    });
  }

  function closeSelect(select, restoreFocus = false) {
    if (!select) return;
    select.classList.remove('is-open');
    menuFor(select)?.classList.remove('is-open');
    const button = select.querySelector('.liquid-select-button');
    button?.setAttribute('aria-expanded', 'false');
    button?.removeAttribute('aria-activedescendant');
    if (restoreFocus) button?.focus();
    if (openSelect === select) openSelect = null;
  }

  function positionMenu(wrapper) {
    const menu = menuFor(wrapper);
    const button = wrapper.querySelector('.liquid-select-button');
    if (!menu || !button) return;

    const rect = button.getBoundingClientRect();
    const phoneRect = wrapper.closest('.phone')?.getBoundingClientRect();
    const viewportTop = phoneRect?.top ?? 0;
    const viewportBottom = phoneRect?.bottom ?? window.innerHeight;
    const gap = 8;
    const availableBelow = viewportBottom - rect.bottom - gap;
    const menuHeight = Math.min(menu.scrollHeight, 288);
    const availableAbove = rect.top - viewportTop - gap;
    const opensUp = availableBelow < menuHeight && availableAbove > availableBelow;

    menu.style.setProperty('--select-left', `${Math.round(rect.left)}px`);
    menu.style.setProperty('--select-top', opensUp
      ? `${Math.round(Math.max(viewportTop + gap, rect.top - menuHeight - gap))}px`
      : `${Math.round(rect.bottom + gap)}px`);
    menu.style.setProperty('--select-width', `${Math.round(rect.width)}px`);
    menu.style.setProperty('--select-max-height', `${Math.max(120, Math.round(opensUp ? availableAbove : availableBelow))}px`);
  }

  function setActiveOption(wrapper, index, scroll = true) {
    const options = optionsFor(wrapper);
    if (!options.length) return;
    const bounded = Math.max(0, Math.min(index, options.length - 1));
    options.forEach((option) => option.classList.remove('is-focused'));
    const active = options[bounded];
    active.classList.add('is-focused');
    wrapper.dataset.activeIndex = String(bounded);
    wrapper.querySelector('.liquid-select-button')?.setAttribute('aria-activedescendant', active.id);
    if (scroll) active.scrollIntoView({ block: 'nearest' });
  }

  function chooseOption(wrapper, optionIndex) {
    const native = wrapper.querySelector('select');
    const option = native.options[optionIndex];
    if (!option || option.disabled) return;
    native.selectedIndex = optionIndex;
    native.dispatchEvent(new Event('change', { bubbles: true }));
    syncSelect(wrapper);
    closeSelect(wrapper, true);
  }

  function syncSelect(wrapper) {
    const native = wrapper.querySelector('select');
    const value = wrapper.querySelector('.liquid-select-value');
    const options = [...menuFor(wrapper).querySelectorAll('.liquid-select-option')];
    const selected = native.options[native.selectedIndex];

    if (value) value.textContent = selected?.textContent || '';
    options.forEach((option) => {
      const isSelected = Number(option.dataset.optionIndex) === native.selectedIndex;
      option.classList.toggle('is-selected', isSelected);
      option.setAttribute('aria-selected', String(isSelected));
    });
    wrapper.classList.toggle('is-disabled', native.disabled);
    wrapper.querySelector('.liquid-select-button').disabled = native.disabled;
  }

  function openCustomSelect(wrapper) {
    if (wrapper.classList.contains('is-disabled')) return;
    if (openSelect && openSelect !== wrapper) closeSelect(openSelect);

    wrapper.classList.add('is-open');
    openSelect = wrapper;
    menuFor(wrapper).classList.add('is-open');
    const button = wrapper.querySelector('.liquid-select-button');
    button.setAttribute('aria-expanded', 'true');
    positionMenu(wrapper);

    const enabled = optionsFor(wrapper);
    const selectedPosition = enabled.findIndex((option) => option.classList.contains('is-selected'));
    setActiveOption(wrapper, selectedPosition < 0 ? 0 : selectedPosition);
  }

  function enhanceSelect(native) {
    if (native.multiple || native.dataset.nativeSelect === 'true' || native.closest('.liquid-select')) return;

    const id = native.id || `liquid-select-${++uid}`;
    const explicitLabel = document.querySelector(`label[for="${CSS.escape(id)}"]`);
    native.id = `${id}-native`;

    const wrapper = document.createElement('div');
    wrapper.className = 'liquid-select';
    wrapper.dir = native.closest('[dir]')?.dir || document.documentElement.dir || 'ltr';
    if (native.style.width) wrapper.style.width = native.style.width;
    if (native.classList.contains('select')) wrapper.classList.add('liquid-select-field');

    const button = document.createElement('button');
    button.type = 'button';
    button.id = id;
    button.className = 'liquid-select-button';
    button.setAttribute('role', 'combobox');
    button.setAttribute('aria-haspopup', 'listbox');
    button.setAttribute('aria-expanded', 'false');

    const listId = `${id}-listbox`;
    wrapper.dataset.menuId = listId;
    button.setAttribute('aria-controls', listId);
    const labelledBy = native.getAttribute('aria-labelledby');
    if (labelledBy) button.setAttribute('aria-labelledby', labelledBy);
    else if (explicitLabel?.id) button.setAttribute('aria-labelledby', explicitLabel.id);
    else if (explicitLabel) button.setAttribute('aria-label', explicitLabel.textContent.trim());
    else if (native.getAttribute('aria-label')) button.setAttribute('aria-label', native.getAttribute('aria-label'));

    button.innerHTML = `
      <span class="liquid-select-value"></span>
      <span class="liquid-select-chevron" aria-hidden="true">
        <svg viewBox="0 0 16 16" focusable="false"><path d="m4 6 4 4 4-4"/></svg>
      </span>`;

    const menu = document.createElement('div');
    menu.className = 'liquid-select-menu';
    if (native.closest('.phone')) menu.classList.add('is-phone-select');
    menu.id = listId;
    menu.setAttribute('role', 'listbox');
    menu.setAttribute('aria-labelledby', button.id || '');

    [...native.options].forEach((option, optionIndex) => {
      const item = document.createElement('button');
      item.type = 'button';
      item.id = `${listId}-option-${optionIndex}`;
      item.className = 'liquid-select-option';
      item.dataset.optionIndex = String(optionIndex);
      item.setAttribute('role', 'option');
      item.setAttribute('aria-selected', String(option.selected));
      if (option.disabled) item.setAttribute('aria-disabled', 'true');
      item.innerHTML = `
        <span>${option.textContent}</span>
        <svg class="liquid-select-check" viewBox="0 0 18 18" aria-hidden="true">
          <path d="m4 9 3.2 3.2L14 5.8"/>
        </svg>`;
      item.addEventListener('click', () => chooseOption(wrapper, optionIndex));
      item.addEventListener('pointerenter', () => {
        const enabled = optionsFor(wrapper);
        setActiveOption(wrapper, enabled.indexOf(item), false);
      });
      menu.append(item);
    });

    native.parentNode.insertBefore(wrapper, native);
    wrapper.append(native, button);
    document.body.append(menu);
    native.classList.add('liquid-select-native');
    native.tabIndex = -1;

    button.addEventListener('click', () => {
      wrapper.classList.contains('is-open') ? closeSelect(wrapper) : openCustomSelect(wrapper);
    });

    button.addEventListener('keydown', (event) => {
      const options = optionsFor(wrapper);
      const current = Number(wrapper.dataset.activeIndex || 0);
      if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
        event.preventDefault();
        if (!wrapper.classList.contains('is-open')) openCustomSelect(wrapper);
        setActiveOption(wrapper, current + (event.key === 'ArrowDown' ? 1 : -1));
      } else if (event.key === 'Home' || event.key === 'End') {
        event.preventDefault();
        if (!wrapper.classList.contains('is-open')) openCustomSelect(wrapper);
        setActiveOption(wrapper, event.key === 'Home' ? 0 : options.length - 1);
      } else if ((event.key === 'Enter' || event.key === ' ') && wrapper.classList.contains('is-open')) {
        event.preventDefault();
        const focused = options[Number(wrapper.dataset.activeIndex || 0)];
        if (focused) chooseOption(wrapper, Number(focused.dataset.optionIndex));
      } else if (event.key === 'Escape') {
        event.preventDefault();
        closeSelect(wrapper);
      } else if (event.key.length === 1 && /\S/.test(event.key)) {
        const search = `${wrapper.dataset.typeahead || ''}${event.key}`.toLocaleLowerCase();
        wrapper.dataset.typeahead = search;
        clearTimeout(wrapper._typeaheadTimer);
        wrapper._typeaheadTimer = setTimeout(() => { wrapper.dataset.typeahead = ''; }, 600);
        const match = options.findIndex((option) => option.textContent.trim().toLocaleLowerCase().startsWith(search));
        if (match >= 0) {
          if (!wrapper.classList.contains('is-open')) openCustomSelect(wrapper);
          setActiveOption(wrapper, match);
        }
      }
    });

    native.addEventListener('change', () => syncSelect(wrapper));
    syncSelect(wrapper);
    enhanceGlassSurface(button);
  }

  function initialize() {
    addAmbientLight();
    document.querySelectorAll(surfaceSelector).forEach(enhanceGlassSurface);
    document.querySelectorAll('select').forEach(enhanceSelect);

    document.addEventListener('pointerdown', (event) => {
      if (
        openSelect
        && !openSelect.contains(event.target)
        && !menuFor(openSelect)?.contains(event.target)
      ) closeSelect(openSelect);
    });
    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && openSelect) closeSelect(openSelect, true);
    });
    window.addEventListener('resize', () => openSelect && positionMenu(openSelect), { passive: true });
    window.addEventListener('scroll', () => openSelect && positionMenu(openSelect), { passive: true, capture: true });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initialize, { once: true });
  } else {
    initialize();
  }
})();
