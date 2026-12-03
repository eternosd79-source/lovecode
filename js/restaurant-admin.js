(function () {
  'use strict';

  const login = document.getElementById('raLogin');
  const app = document.getElementById('raApp');
  const loginForm = document.getElementById('raLoginForm');
  const loginError = document.getElementById('raLoginError');
  const signOut = document.getElementById('raSignOut');
  const restaurantForm = document.getElementById('raCreateRestaurant');
  const qrForm = document.getElementById('raCreateQr');
  const restaurantList = document.getElementById('raRestaurantsList');
  const qrList = document.getElementById('raQrList');

  let db = null;
  let restaurants = [];
  let selectedRestaurantId = '';

  function message(node, text, kind) {
    node.textContent = text;
    node.className = kind === 'success' ? 'ra-success' : 'ra-error';
    node.hidden = !text;
  }

  function setBusy(button, busy, label) {
    button.disabled = busy;
    button.textContent = busy ? 'Guardando…' : label;
  }

  function safeSlug(value) {
    return String(value || '')
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-+|-+$/g, '')
      .slice(0, 49);
  }

  function escapeSqlLiteral(value) {
    return String(value || '').replace(/'/g, "''");
  }

  function makeManagerSql(restaurantId, email) {
    return [
      "UPDATE auth.users",
      "SET raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)",
      "  || jsonb_build_object(",
      "    'role', 'restaurant_manager',",
      "    'restaurant_id', '" + escapeSqlLiteral(restaurantId) + "'",
      "  )",
      "WHERE lower(email) = lower('" + escapeSqlLiteral(email) + "');",
      "",
      "-- Comprueba que la consulta anterior haya actualizado exactamente una cuenta.",
      "-- El gerente debe cerrar sesión y volver a entrar para renovar su JWT."
    ].join("\n");
  }

  function publicQrUrl(token) {
    const url = new URL('/', window.location.origin);
    url.searchParams.set('qr', token);
    url.hash = 'catalogo';
    return url.href;
  }

  function downloadCanvas(target, fileName) {
    const canvas = target.querySelector('canvas');
    const image = target.querySelector('img');
    const dataUrl = canvas
      ? canvas.toDataURL('image/png')
      : (image && image.src.startsWith('data:image/') ? image.src : '');
    if (!dataUrl) throw new Error('El QR todavía no está listo');
    const link = document.createElement('a');
    link.href = dataUrl;
    link.download = fileName;
    document.body.appendChild(link);
    link.click();
    link.remove();
  }

  function renderQrCodes(codes) {
    qrList.replaceChildren();
    if (!codes.length) {
      const empty = document.createElement('p');
      empty.className = 'ra-muted';
      empty.textContent = 'Este restaurante aún no tiene códigos QR.';
      qrList.appendChild(empty);
      return;
    }

    for (const code of codes) {
      const card = document.createElement('article');
      card.className = 'ra-qr-card';

      const target = document.createElement('div');
      target.className = 'ra-qr';
      card.appendChild(target);

      const content = document.createElement('div');
      const title = document.createElement('h3');
      title.textContent = code.table_label || 'Código QR';
      const campaign = document.createElement('p');
      campaign.textContent = (code.campaign_label || 'Sin campaña') + (code.active ? '' : ' · Inactivo');
      const token = document.createElement('span');
      token.className = 'ra-token';
      token.textContent = code.qr_token;
      const input = document.createElement('input');
      input.className = 'ra-link';
      input.readOnly = true;
      input.value = publicQrUrl(code.qr_token);

      const actions = document.createElement('div');
      actions.className = 'ra-actions';

      const copy = document.createElement('button');
      copy.type = 'button';
      copy.className = 'btn-secondary ra-small';
      copy.textContent = 'Copiar enlace';
      copy.addEventListener('click', async () => {
        try {
          await navigator.clipboard.writeText(input.value);
          copy.textContent = 'Copiado';
        } catch {
          input.focus(); input.select(); document.execCommand('copy');
        }
      });

      const download = document.createElement('button');
      download.type = 'button';
      download.className = 'btn-secondary ra-small';
      download.textContent = 'Descargar PNG';
      download.addEventListener('click', () => {
        try {
          const label = safeSlug(code.table_label || 'mesa') || 'mesa';
          downloadCanvas(target, 'corazoncodigo-' + label + '.png');
        } catch (error) {
          alert(error.message || 'No se pudo descargar el QR.');
        }
      });

      const toggle = document.createElement('button');
      toggle.type = 'button';
      toggle.className = 'btn-secondary ra-small';
      toggle.textContent = code.active ? 'Desactivar' : 'Activar';
      toggle.addEventListener('click', async () => {
        toggle.disabled = true;
        const { error } = await db.from('restaurant_qr_codes')
          .update({ active: !code.active })
          .eq('id', code.id)
          .eq('restaurant_id', selectedRestaurantId);
        if (error) alert(error.message);
        await loadQrCodes();
      });

      actions.append(copy, download, toggle);
      content.append(title, campaign, token, input, actions);
      card.appendChild(content);
      qrList.appendChild(card);

      if (window.QRCode) {
        new window.QRCode(target, {
          text: input.value,
          width: 104,
          height: 104,
          correctLevel: window.QRCode.CorrectLevel.H
        });
      } else {
        target.textContent = 'QR no disponible';
      }
    }
  }

  async function loadQrCodes() {
    if (!selectedRestaurantId) {
      qrList.textContent = 'Selecciona un restaurante.';
      return;
    }
    const { data, error } = await db.from('restaurant_qr_codes')
      .select('id, restaurant_id, qr_token, table_label, campaign_label, active')
      .eq('restaurant_id', selectedRestaurantId)
      .order('created_at', { ascending: false });
    if (error) throw error;
    renderQrCodes(data || []);
  }

  async function loadRestaurants() {
    const { data, error } = await db.from('restaurants')
      .select('id, slug, business_name, status, primary_color, contact_email')
      .order('created_at', { ascending: false });
    if (error) throw error;
    restaurants = data || [];
    restaurantList.replaceChildren();

    const select = document.getElementById('raRestaurantSelect');
    const current = select.value;
    select.replaceChildren(new Option('Selecciona un restaurante', ''));
    for (const restaurant of restaurants) {
      select.add(new Option(restaurant.business_name + ' · ' + restaurant.slug, restaurant.id));
      const row = document.createElement('article');
      row.className = 'ra-row';
      const info = document.createElement('div');
      const name = document.createElement('h3');
      name.textContent = restaurant.business_name;
      const meta = document.createElement('p');
      meta.textContent = restaurant.slug + ' · ' + restaurant.status + (restaurant.contact_email ? ' · ' + restaurant.contact_email : '');
      const color = document.createElement('span');
      color.className = 'ra-token';
      color.textContent = restaurant.primary_color || '#C026D3';
      info.append(name, meta, color);
      const actions = document.createElement('div');
      actions.className = 'ra-actions';
      const choose = document.createElement('button');
      choose.type = 'button';
      choose.className = 'btn-secondary ra-small';
      choose.textContent = 'Ver QR';
      choose.addEventListener('click', async () => {
        selectedRestaurantId = restaurant.id;
        select.value = restaurant.id;
        document.getElementById('raQrHeading').textContent = 'QR · ' + restaurant.business_name;
        await loadQrCodes();
      });

      const toggleStatus = document.createElement('button');
      toggleStatus.type = 'button';
      toggleStatus.className = 'btn-secondary ra-small';
      toggleStatus.textContent = restaurant.status === 'active' ? 'Pausar local' : 'Activar local';
      toggleStatus.addEventListener('click', async () => {
        const nextStatus = restaurant.status === 'active' ? 'paused' : 'active';
        const action = nextStatus === 'paused' ? 'pausar' : 'activar';
        if (!window.confirm('¿Seguro que deseas ' + action + ' ' + restaurant.business_name + '?')) return;
        toggleStatus.disabled = true;
        const { error } = await db.from('restaurants')
          .update({ status: nextStatus })
          .eq('id', restaurant.id);
        if (error) {
          alert(error.message || 'No se pudo cambiar el estado del restaurante.');
          toggleStatus.disabled = false;
          return;
        }
        await loadRestaurants();
        if (selectedRestaurantId === restaurant.id) await loadQrCodes();
      });

      actions.append(choose, toggleStatus);
      row.append(info, actions);
      restaurantList.appendChild(row);
    }
    if (!restaurants.length) {
      const empty = document.createElement('p');
      empty.className = 'ra-muted';
      empty.textContent = 'Todavía no hay restaurantes registrados.';
      restaurantList.appendChild(empty);
    }

    if (restaurants.some(item => item.id === current)) {
      select.value = current;
      selectedRestaurantId = current;
      await loadQrCodes();
    } else if (restaurants.length) {
      selectedRestaurantId = restaurants[0].id;
      select.value = selectedRestaurantId;
      document.getElementById('raQrHeading').textContent = 'QR · ' + restaurants[0].business_name;
      await loadQrCodes();
    }
  }

  async function showApp(user) {
    if (user?.app_metadata?.role !== 'admin') {
      await db.auth.signOut();
      message(loginError, 'Esta cuenta no tiene permisos de administrador global.', 'error');
      return;
    }
    login.hidden = true;
    app.hidden = false;
    signOut.hidden = false;
    await loadRestaurants();
  }

  async function init() {
    const config = window.getSupabaseConfig?.();
    if (!config?.url || !config?.key || !window.supabase?.createClient) {
      message(loginError, 'No se pudo inicializar Supabase.', 'error');
      return;
    }
    db = window.supabase.createClient(config.url, config.key, {
      auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
    });
    const { data, error } = await db.auth.getSession();
    if (error) console.warn('[RestaurantAdmin] Session lookup failed:', error.message);
    if (data?.session?.user) {
      try { await showApp(data.session.user); }
      catch (err) { message(loginError, err.message || 'No se pudo cargar la gestión.', 'error'); }
    }
  }

  loginForm.addEventListener('submit', async event => {
    event.preventDefault();
    loginError.hidden = true;
    const button = document.getElementById('raLoginButton');
    button.disabled = true;
    try {
      const { data, error } = await db.auth.signInWithPassword({
        email: document.getElementById('raEmail').value.trim(),
        password: document.getElementById('raPassword').value
      });
      if (error) throw error;
      await showApp(data.user);
    } catch (err) {
      message(loginError, err.message || 'No se pudo iniciar sesión.', 'error');
    } finally {
      button.disabled = false;
    }
  });

  document.getElementById('raBusinessName').addEventListener('input', event => {
    const slug = document.getElementById('raSlug');
    if (!slug.dataset.manual) slug.value = safeSlug(event.target.value);
  });
  document.getElementById('raSlug').addEventListener('input', event => { event.target.dataset.manual = 'true'; });

  restaurantForm.addEventListener('submit', async event => {
    event.preventDefault();
    const button = document.getElementById('raCreateRestaurantButton');
    const msg = document.getElementById('raRestaurantMessage');
    message(msg, '', '');
    setBusy(button, true, 'Crear restaurante');
    try {
      const payload = {
        business_name: document.getElementById('raBusinessName').value.trim(),
        slug: safeSlug(document.getElementById('raSlug').value),
        primary_color: document.getElementById('raColor').value,
        contact_name: document.getElementById('raContactName').value.trim() || null,
        contact_email: document.getElementById('raContactEmail').value.trim() || null,
        status: 'active'
      };
      const { data, error } = await db.from('restaurants').insert(payload)
        .select('id, slug, business_name').single();
      if (error) throw error;
      message(msg, 'Restaurante creado. Ya puedes generar QR por mesa.', 'success');

      const email = payload.contact_email;
      if (email) {
        document.getElementById('raManagerSql').value = makeManagerSql(data.id, email);
        document.getElementById('raManagerSqlWrap').hidden = false;
      }
      restaurantForm.reset();
      document.getElementById('raColor').value = '#C026D3';
      document.getElementById('raSlug').dataset.manual = '';
      await loadRestaurants();
      document.getElementById('raRestaurantSelect').value = data.id;
      selectedRestaurantId = data.id;
      document.getElementById('raQrHeading').textContent = 'QR · ' + data.business_name;
      await loadQrCodes();
    } catch (err) {
      message(msg, err.message || 'No se pudo crear el restaurante.', 'error');
    } finally {
      setBusy(button, false, 'Crear restaurante');
    }
  });

  document.getElementById('raRestaurantSelect').addEventListener('change', async event => {
    selectedRestaurantId = event.target.value;
    const restaurant = restaurants.find(item => item.id === selectedRestaurantId);
    document.getElementById('raQrHeading').textContent = restaurant ? 'QR · ' + restaurant.business_name : 'Códigos QR';
    try { await loadQrCodes(); }
    catch (err) { alert(err.message || 'No se pudieron cargar los QR.'); }
  });

  qrForm.addEventListener('submit', async event => {
    event.preventDefault();
    const button = document.getElementById('raCreateQrButton');
    const msg = document.getElementById('raQrMessage');
    message(msg, '', '');
    if (!selectedRestaurantId) {
      message(msg, 'Selecciona un restaurante antes de crear el QR.', 'error');
      return;
    }
    setBusy(button, true, 'Crear código QR');
    try {
      const payload = {
        restaurant_id: selectedRestaurantId,
        table_label: document.getElementById('raTableLabel').value.trim(),
        campaign_label: document.getElementById('raCampaignLabel').value.trim() || null,
        active: true
      };
      const { error } = await db.from('restaurant_qr_codes').insert(payload);
      if (error) throw error;
      message(msg, 'Código QR creado correctamente.', 'success');
      qrForm.reset();
      await loadQrCodes();
    } catch (err) {
      message(msg, err.message || 'No se pudo crear el QR.', 'error');
    } finally {
      setBusy(button, false, 'Crear código QR');
    }
  });

  document.getElementById('raCopyManagerSql').addEventListener('click', async () => {
    const textarea = document.getElementById('raManagerSql');
    try {
      await navigator.clipboard.writeText(textarea.value);
      document.getElementById('raCopyManagerSql').textContent = 'SQL copiado';
    } catch {
      textarea.focus(); textarea.select(); document.execCommand('copy');
    }
  });

  document.getElementById('raRefresh').addEventListener('click', async () => {
    try { await loadRestaurants(); }
    catch (err) { alert(err.message || 'No se pudo actualizar.'); }
  });

  signOut.addEventListener('click', async () => {
    if (db) await db.auth.signOut();
    app.hidden = true;
    signOut.hidden = true;
    login.hidden = false;
    loginForm.reset();
  });

  init();
})();
