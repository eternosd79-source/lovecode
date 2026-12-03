(function () {
  'use strict';

  const loginSection = document.getElementById('partnerLogin');
  const dashboard = document.getElementById('partnerDashboard');
  const loginForm = document.getElementById('partnerLoginForm');
  const loginError = document.getElementById('partnerLoginError');
  const loginButton = document.getElementById('partnerLoginButton');
  const signOutButton = document.getElementById('partnerSignOut');
  const ordersBody = document.getElementById('partnerOrdersBody');
  const qrList = document.getElementById('partnerQrList');

  let client = null;
  let activeRestaurant = null;

  const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

  function showError(message) {
    loginError.textContent = message;
    loginError.hidden = false;
  }

  function setLoading(isLoading) {
    loginButton.disabled = isLoading;
    loginButton.textContent = isLoading ? 'Verificando…' : 'Entrar al panel';
  }

  function formatDate(value) {
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return '—';
    return date.toLocaleString('es-EC', {
      day: '2-digit', month: 'short', year: 'numeric',
      hour: '2-digit', minute: '2-digit'
    });
  }

  function addCell(row, value) {
    const cell = document.createElement('td');
    cell.textContent = String(value ?? '—');
    row.appendChild(cell);
    return cell;
  }

  function renderOrders(orders) {
    ordersBody.replaceChildren();
    document.getElementById('partnerOrdersEmpty').hidden = orders.length > 0;

    for (const order of orders) {
      const row = document.createElement('tr');
      addCell(row, formatDate(order.created_at));
      addCell(row, order.customer_name || 'Cliente');
      addCell(row, order.restaurant_table_label || 'QR general');
      addCell(row, (order.plan_name || '').split('(')[0].trim() || '—');

      const statusCell = document.createElement('td');
      const pill = document.createElement('span');
      const known = ['paid', 'pending', 'expired', 'cancelled'];
      const status = known.includes(order.status) ? order.status : 'pending';
      pill.className = 'partner-pill ' + status;
      pill.textContent = status === 'paid' ? 'Activo' :
        status === 'pending' ? 'Pendiente' :
        status === 'expired' ? 'Expirado' : 'Cancelado';
      statusCell.appendChild(pill);
      row.appendChild(statusCell);
      ordersBody.appendChild(row);
    }
  }

  function renderQrCodes(codes) {
    qrList.replaceChildren();
    const activeCodes = codes.filter(code => code.active && UUID_RE.test(code.qr_token || ''));
    document.getElementById('partnerQrCount').textContent = activeCodes.length + ' activos';

    if (activeCodes.length === 0) {
      const empty = document.createElement('div');
      empty.className = 'partner-empty';
      empty.textContent = 'Aún no hay códigos QR activos. Solicita a CorazónCódigo que configure las mesas de tu local.';
      qrList.appendChild(empty);
      return;
    }

    for (const code of activeCodes) {
      const card = document.createElement('article');
      card.className = 'partner-qr-card';

      const qr = document.createElement('div');
      qr.className = 'partner-qr-code';
      const target = document.createElement('div');
      qr.appendChild(target);

      const info = document.createElement('div');
      const heading = document.createElement('h3');
      heading.textContent = code.table_label || 'Código QR';
      const campaign = document.createElement('p');
      campaign.textContent = code.campaign_label || 'Experiencia del restaurante';
      const input = document.createElement('input');
      input.className = 'partner-qr-link';
      input.readOnly = true;
      const url = new URL('/', window.location.origin);
      url.searchParams.set('qr', code.qr_token);
      url.hash = 'catalogo';
      input.value = url.href;

      const copy = document.createElement('button');
      copy.type = 'button';
      copy.className = 'btn-secondary partner-copy';
      copy.innerHTML = '<i class="fa-solid fa-copy" aria-hidden="true"></i> Copiar enlace';
      copy.addEventListener('click', async () => {
        try {
          await navigator.clipboard.writeText(input.value);
          copy.textContent = 'Enlace copiado';
        } catch {
          input.focus();
          input.select();
          document.execCommand('copy');
        }
      });

      const download = document.createElement('button');
      download.type = 'button';
      download.className = 'btn-secondary partner-copy';
      download.innerHTML = '<i class="fa-solid fa-download" aria-hidden="true"></i> Descargar QR PNG';
      download.addEventListener('click', () => {
        try {
          const canvas = target.querySelector('canvas');
          const image = target.querySelector('img');
          const dataUrl = canvas
            ? canvas.toDataURL('image/png')
            : (image && image.src.startsWith('data:image/') ? image.src : '');
          if (!dataUrl) throw new Error('El QR todavía no está listo');

          const link = document.createElement('a');
          link.href = dataUrl;
          const safeLabel = String(code.table_label || 'restaurante')
            .normalize('NFD')
            .replace(/[\u0300-\u036f]/g, '')
            .replace(/[^a-z0-9_-]/gi, '-')
            .replace(/-+/g, '-')
            .slice(0, 40);
          link.download = 'corazoncodigo-qr-' + safeLabel + '.png';
          document.body.appendChild(link);
          link.click();
          link.remove();
        } catch (error) {
          alert(error.message || 'No se pudo descargar el QR.');
        }
      });

      info.append(heading, campaign, input, copy, download);
      card.append(qr, info);
      qrList.appendChild(card);

      if (typeof window.QRCode === 'function') {
        new window.QRCode(target, {
          text: url.href,
          width: 100,
          height: 100,
          colorDark: '#111111',
          colorLight: '#ffffff',
          correctLevel: window.QRCode.CorrectLevel.H
        });
      } else {
        target.textContent = 'QR no disponible';
      }
    }
  }

  async function loadDashboard(user) {
    const role = user?.app_metadata?.role;
    const restaurantId = user?.app_metadata?.restaurant_id;
    if (role !== 'restaurant_manager' || !UUID_RE.test(restaurantId || '')) {
      await client.auth.signOut();
      showError('Esta cuenta no tiene permisos de gerente de restaurante.');
      return;
    }

    const [restaurantResult, ordersResult, qrResult] = await Promise.all([
      client.from('restaurants')
        .select('id, business_name, slug, logo_url, primary_color')
        .eq('id', restaurantId)
        .maybeSingle(),
      client.from('orders')
        .select('id, customer_name, plan_name, price, status, created_at, restaurant_table_label')
        .eq('restaurant_id', restaurantId)
        .order('created_at', { ascending: false })
        .limit(100),
      client.from('restaurant_qr_codes')
        .select('id, qr_token, table_label, campaign_label, active')
        .eq('restaurant_id', restaurantId)
        .order('created_at', { ascending: false })
    ]);

    if (restaurantResult.error) throw restaurantResult.error;
    if (ordersResult.error) throw ordersResult.error;
    if (qrResult.error) throw qrResult.error;

    activeRestaurant = restaurantResult.data;
    if (!activeRestaurant || activeRestaurant.id !== restaurantId) {
      await client.auth.signOut();
      showError('No encontramos un restaurante asociado a esta cuenta.');
      return;
    }

    document.getElementById('partnerRestaurantName').textContent = activeRestaurant.business_name;
    if (activeRestaurant.primary_color && /^#[0-9a-f]{6}$/i.test(activeRestaurant.primary_color)) {
      document.documentElement.style.setProperty('--accent-cyan', activeRestaurant.primary_color);
    }

    const orders = ordersResult.data || [];
    const paid = orders.filter(order => order.status === 'paid');
    const total = paid.reduce((sum, order) => sum + (Number(order.price) || 0), 0);
    document.getElementById('partnerTotalOrders').textContent = String(orders.length);
    document.getElementById('partnerPaidOrders').textContent = String(paid.length);
    document.getElementById('partnerTotalSales').textContent = '$' + total.toFixed(2);

    renderOrders(orders);
    renderQrCodes(qrResult.data || []);

    loginSection.hidden = true;
    dashboard.hidden = false;
    signOutButton.hidden = false;
  }

  async function initialize() {
    const config = window.getSupabaseConfig?.();
    if (!config?.url || !config?.key || !window.supabase?.createClient) {
      showError('No se pudo inicializar el servicio de acceso. Contacta a soporte.');
      return;
    }

    client = window.supabase.createClient(config.url, config.key, {
      auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
    });

    const { data, error } = await client.auth.getSession();
    if (error) console.warn('[RestaurantDashboard] Session check failed:', error.message);
    if (data?.session?.user) {
      try { await loadDashboard(data.session.user); }
      catch (loadError) { showError(loadError?.message || 'No se pudo cargar el panel.'); }
    }
  }

  loginForm.addEventListener('submit', async (event) => {
    event.preventDefault();
    if (!client) return;
    loginError.hidden = true;
    setLoading(true);
    try {
      const email = document.getElementById('partnerEmail').value.trim();
      const password = document.getElementById('partnerPassword').value;
      const { data, error } = await client.auth.signInWithPassword({ email, password });
      if (error) throw error;
      await loadDashboard(data.user);
    } catch (error) {
      showError(error?.message || 'No se pudo iniciar sesión.');
    } finally {
      setLoading(false);
    }
  });

  signOutButton.addEventListener('click', async () => {
    if (client) await client.auth.signOut();
    dashboard.hidden = true;
    signOutButton.hidden = true;
    loginSection.hidden = false;
    loginForm.reset();
  });

  initialize();
})();
