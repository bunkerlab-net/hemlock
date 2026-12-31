// The console's host: code flow with PKCE, then same-origin JSON requests.
const { client, realm, api } = document.body.dataset
const admin = document.body.dataset.admin === 'true'
const issuer = new URL(realm, location.origin), base = new URL(api, location.origin)
const endpoint = name => new URL(`${issuer.href}/protocol/openid-connect/${name}`)
const home = admin ? new URL(location.pathname, location.origin).href : `${base.href}/`, key = `${client}:${issuer.href}`
const redirect = new URLSearchParams(location.search).has('kc_locale')
  ? `${home}?kc_locale=${encodeURIComponent(document.documentElement.lang)}` : home
const pagePath = () => admin ? location.hash.slice(1) : location.pathname.slice(base.pathname.length).replace(/\/+$/, '')
const addressOf = page => admin ? redirect + '#' + page : (page ? base.href + page : home) + new URL(redirect).search
const encode = new TextEncoder(), decode = new TextDecoder()
const url64 = bytes => btoa(String.fromCharCode(...bytes)).replaceAll('/', '_').replaceAll('+', '-').replace(/=+$/, '')
const random = () => url64(crypto.getRandomValues(new Uint8Array(32)))
const failed = () => { document.querySelector('aside').hidden = false }
let token, expires, timer, refreshing, leaving = false, retry = false

async function login(action, again = false) {
  if (leaving) return
  leaving = true
  clearTimeout(timer)
  if (again && retry) return failed()
  const state = random(), verifier = random()
  const challenge = url64(new Uint8Array(await crypto.subtle.digest('SHA-256', encode.encode(verifier))))
  const params = new URLSearchParams({ client_id: client, redirect_uri: redirect, response_type: 'code',
    scope: 'openid', state, code_challenge_method: 'S256', code_challenge: challenge })
  if (action) params.set('kc_action', action)
  params.set('ui_locales', document.documentElement.lang)
  sessionStorage.setItem(key, JSON.stringify({ state, verifier, page: pagePath(), retry: again }))
  location.replace(`${endpoint('auth')}?${params}`)
}

async function exchange(fields) {
  const response = await fetch(endpoint('token'), { method: 'POST', redirect: 'error', credentials: 'omit',
    body: new URLSearchParams({ client_id: client, ...fields }) })
  if (!response.ok) throw Error('Login expired')
  token = await response.json()
  const delay = Math.max(1000, token.expires_in * 1000 - Math.min(10000, token.expires_in * 200))
  expires = Date.now() + delay
  clearTimeout(timer)
  if (!leaving) timer = setTimeout(refresh, delay)
}

function refresh() {
  return refreshing ??= exchange({ grant_type: 'refresh_token', refresh_token: token.refresh_token })
    .catch(() => login(null, true)).finally(() => { refreshing = null })
}

// ui.web exposes only single-line text edits. Let the browser own typed
// controls, multiline text and, in particular, password manager interaction.
let password, transfer
const sealedValues = new Map()
function consume(handle, kind) {
  const once = transfer
  transfer = undefined
  if (!once || once.handle !== handle || once.kind !== kind) throw Error('Invalid handle')
  return once
}
function edit({ path, action, body }) {
  const dialog = document.createElement('dialog'), form = document.createElement('form')
  form.method = 'dialog'
  dialog.append(form)
  function field(type, text) {
    const label = document.createElement('label')
    const input = document.createElement(type === 'textarea' ? 'textarea' : 'input')
    if (type !== 'textarea') input.type = type
    label.append(text, input)
    form.append(label)
    return input
  }
  const secret = action === 'password'
  const input = field(['private', 'document'].includes(action) ? 'textarea' : ['protected', 'reveal', 'seal'].includes(action) ? 'password' : action, body.label)
  dialog.setAttribute('aria-label', body.label)
  let confirm, temporary
  if (secret) {
    password = undefined
    confirm = field('password', body.confirm)
    for (const box of [input, confirm]) {
      box.required = true
      box.autocomplete = 'new-password'
      box.oninput = () => confirm.setCustomValidity(input.value === confirm.value ? '' : body.mismatch)
    }
    temporary = field('checkbox', body.temporary)
    temporary.checked = true
  } else if (action === 'reveal' || action === 'document') {
    if (action === 'reveal') input.type = 'text'
    else input.rows = 15
    input.readOnly = true
    input.value = body.value
    input.autocomplete = 'off'
  } else if (['protected', 'seal', 'private'].includes(action)) {
    if (action === 'private') { input.rows = 8; input.spellcheck = false; input.style.webkitTextSecurity = 'disc' }
    input.autocomplete = 'new-password'
  } else {
    for (const key of ['min', 'max', 'step', 'placeholder', 'rows', 'cols']) {
      if (body[key]) input.setAttribute(key, body[key])
    }
    input.value = body.value
  }
  const save = document.createElement('button'), cancel = document.createElement('button')
  save.textContent = body.save
  cancel.textContent = body.cancel
  cancel.type = 'button'
  cancel.onclick = () => dialog.close()
  form.append(save, cancel)
  document.body.append(dialog)
  return new Promise(resolve => {
    let result
    form.onsubmit = event => {
      event.preventDefault()
      if (action === 'reveal' || action === 'document') {
        navigator.clipboard.writeText(input.value).then(() => { save.textContent = body.copied }, () => {
          input.select()
          save.textContent = body.error
        })
        return
      }
      if (secret) {
        const handle = random()
        password = { handle, path, value: input.value, temporary: temporary.checked }
        result = { handle }
      } else if (action === 'seal' || action === 'private') {
        const handle = random()
        sealedValues.set(body.key, { handle, path, value: input.value })
        result = { handle }
      } else result = { value: input.value }
      dialog.close()
    }
    dialog.onclose = () => {
      form.reset()
      dialog.remove()
      resolve(Response.json(result ?? {}))
    }
    dialog.showModal()
  })
}

// File inputs, key-store passwords and binary downloads stay with the browser.
function files(action, labels) {
  const dialog = document.createElement('dialog'), form = document.createElement('form')
  dialog.setAttribute('aria-label', labels.label)
  dialog.append(form)
  function field(name, type, value = '') {
    const label = document.createElement('label')
    const input = document.createElement(type === 'select' ? 'select' : 'input')
    if (type !== 'select') input.type = type
    input.name = name
    input.value = value
    input.required = true
    if (type === 'password') input.autocomplete = 'new-password'
    label.append(labels[name], input)
    form.append(label)
    return input
  }
  if (labels.file) field('file', 'file')
  if (labels.archiveFormat) {
    const format = field('archiveFormat', 'select')
    if (action === 'upload') for (const name of ['Certificate PEM', 'Public Key PEM', 'JSON Web Key Set']) format.add(new Option(name))
    for (const name of ['PKCS12', 'JKS']) format.add(new Option(name))
    const store = [field('keyAlias', 'text', labels.alias), field('storePassword', 'password')]
    if (action !== 'upload') store.push(field('realmCertificateAlias', 'text', labels.realm))
    if (action !== 'download') store.push(field('keyPassword', 'password'))
    if (action === 'generate-and-download') {
      const size = field('keySize', 'select')
      for (const bits of ['2048', '3072', '4096']) size.add(new Option(bits))
      field('validity', 'number', '10').min = '1'
    }
    format.onchange = () => {
      for (const input of store) input.disabled = input.parentElement.hidden = format.value.includes(' ')
    }
    format.onchange()
  }
  const ok = document.createElement('button'), cancel = document.createElement('button')
  ok.textContent = labels.save
  cancel.type = 'button'
  cancel.textContent = labels.cancel
  cancel.onclick = () => dialog.close()
  form.append(ok, cancel)
  document.body.append(dialog)
  return new Promise(resolve => {
    let data
    form.onsubmit = event => {
      event.preventDefault()
      data = new FormData(form)
      dialog.close()
    }
    dialog.onclose = () => { form.reset(); dialog.remove(); resolve(data) }
    dialog.showModal()
  })
}

function download(blob, filename) {
  const link = document.createElement('a')
  link.href = URL.createObjectURL(blob)
  link.download = filename
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 30000)
}

async function request({ method, path, body, action, plain, handle, filename, sealed }) {
  if (method === 'edit') {
    if (action === 'document') body.value = JSON.stringify(body.value, null, 2)
    return edit({ path, action, body })
  }
  if (method === 'clock') return Response.json({ seconds: Math.floor(Date.now() / 1000) })
  if (method === 'reveal') return edit({ action: 'reveal', body: { ...body, value: consume(handle, 'secret').value } })
  if (method === 'endpoint' || method === 'bundle') {
    const url = new URL(base.href.replace(/\/admin$/, '') + path)
    if (!admin || url.origin !== location.origin || !/^\/(realms|resources)\//.test(path)) throw Error('Invalid destination')
    if (method === 'bundle') return fetch(url, { credentials: 'omit', redirect: 'error' })
    window.open(url, '_blank', 'noopener,noreferrer')
    return Response.json({})
  }
  if (method === 'select') {
    const file = await files('partial', body)
    if (!file) return new Response(null, { status: 204 })
    let value
    try { value = JSON.parse(await file.get('file').text()) } catch { return Response.json({ error: 'invalidRealm' }, { status: 400 }) }
    if (action === 'settings') {
      if (!value || Array.isArray(value) || typeof value !== 'object') return Response.json({ error: 'invalidRealm' }, { status: 400 })
      transfer = { kind: 'import', handle: random(), path, value }
      return Response.json({ handle: transfer.handle, policyEnforcementMode: value.policyEnforcementMode,
        decisionStrategy: value.decisionStrategy, allowRemoteResourceManagement: value.allowRemoteResourceManagement })
    }
    if (action === 'realm') {
      if (!value || Array.isArray(value) || typeof value !== 'object' || typeof value.realm !== 'string') return Response.json({ error: 'invalidRealm' }, { status: 400 })
      transfer = { kind: 'realm', handle: random(), value, path }
      return Response.json({ handle: transfer.handle, realm: value.realm, enabled: value.enabled ?? true })
    }
    const keys = ['users', 'groups', 'clients', 'identityProviders'].filter(key => value?.[key]?.length)
    if (value?.roles?.realm?.length) keys.push('realmRoles')
    if (Object.keys(value?.roles?.client ?? {}).length) keys.push('clientRoles')
    if (!keys.length) return Response.json({ error: 'noResultsFound' }, { status: 400 })
    transfer = { kind: 'partial', handle: random(), value, path }
    return Response.json({ handle: transfer.handle, keys })
  }
  if (action === 'realm') {
    if (method !== 'POST' || path !== '/realms' || !handle || transfer?.kind !== 'realm' || transfer.handle !== handle) throw Error('Invalid destination')
    body = { ...transfer.value, realm: body.realm, enabled: body.enabled }
    handle = undefined
  }
  if (action === 'partial') {
    const once = consume(handle, 'partial')
    if (method !== 'POST' || path !== once.path) throw Error('Invalid destination')
    const { selected, policy } = body
    body = { ifResourceExists: policy }
    for (const key of ['users', 'groups', 'clients', 'identityProviders']) if (selected.includes(key)) body[key] = once.value[key]
    if (selected.includes('realmRoles') || selected.includes('clientRoles')) {
      body.roles = {}
      if (selected.includes('realmRoles')) body.roles.realm = once.value.roles.realm
      if (selected.includes('clientRoles')) body.roles.client = once.value.roles.client
    }
    handle = undefined
  }
  for (const [key, id] of Object.entries(sealed ?? {})) {
    const entry = sealedValues.get(key)
    if (!entry || entry.handle !== id) throw Error('Invalid handle')
    const smtp = method === 'POST' && path === entry.path + '/testSMTPConnection'
    const component = entry.path.match(/^(\/realms\/[^/]+)\/components(?:\/[^/]+)?$/)
    const ldap = component && key === 'bindCredential' && method === 'POST' &&
      (path === component[1] + '/testLDAPConnection' || path === component[1] + '/ldap-server-capabilities')
    if (!smtp && !ldap && entry.path !== path) throw Error('Invalid destination')
    if (smtp || ldap) body[key] = entry.value
    else if (component) (body.config ??= {})[key] = [entry.value]
    else if (/^\/realms\/[^/]+\/(identity-provider|authentication)\//.test(path)) (body.config ??= {})[key] = entry.value
    else if (method === 'POST' && key === 'authorization_header' && /^\/realms\/[^/]+\/ssf\/clients\/[^/]+\/stream$/.test(path)) body.delivery[key] = entry.value
    else body.smtpServer[key] = entry.value
  }
  if (action === 'now') body.notBefore = Math.floor(Date.now() / 1000)
  if (action === 'import') {
    const once = consume(handle, 'import')
    if (method !== 'POST' || once.path !== path) throw Error('Invalid destination')
    body = once.value
  } else if (handle !== undefined) {
    const once = password
    password = undefined
    if (!once || once.handle !== handle || once.path !== path || method !== 'PUT' || !path.endsWith('/reset-password')) throw Error('Invalid handle')
    body = { type: 'password', value: once.value, temporary: once.temporary }
  }
  if (method === 'impersonated') {
    const account = new URL(path)
    if (account.origin !== location.origin) throw Error('Invalid host')
    if (action === 'replace') {
      leaving = true
      clearTimeout(timer)
      token = null
      location.replace(account)
    } else {
      window.open(account, '_blank', 'noopener,noreferrer')
      return Response.json({})
    }
    return
  }
  if (method === 'context') {
    const { messages, locales, actions, light, dark } = document.body.dataset
    const html = document.documentElement
    const payload = token.access_token.split('.')[1].replaceAll('-', '+').replaceAll('_', '/')
    const claims = JSON.parse(decode.decode(Uint8Array.from(atob(payload), c => c.charCodeAt(0))))
    const access = claims.resource_access ?? {}
    const roles = Object.fromEntries(Object.entries(access).map(([key, value]) => [key, value.roles]))
    return Response.json({ name: document.body.dataset.name, messages: JSON.parse(messages), locale: html.lang, rtl: html.dir === 'rtl',
      realmRoles: claims.realm_access?.roles ?? [],
      locales: JSON.parse(locales), actions: JSON.parse(actions), roles, route: pagePath(), loginRealm: decodeURIComponent(issuer.pathname.split('/').at(-1)),
      server: base.href.replace(/\/admin$/, ''),
      palette: JSON.parse(matchMedia('(prefers-color-scheme: dark)').matches ? dark : light) })
  }
  if (method === 'language') {
    warning = ''
    location.replace(`${location.pathname}?kc_locale=${encodeURIComponent(path)}${location.hash}`)
    return
  }
  if (method === 'login') return login(action)
  if (method === 'logout') {
    leaving = true
    clearTimeout(timer)
    const params = new URLSearchParams({ client_id: client, post_logout_redirect_uri: redirect })
    token = null
    location.replace(`${endpoint('logout')}?${params}`)
    return
  }
  if (method === 'account') return window.open(`${issuer.href}/account/`, '_blank', 'noopener,noreferrer')
  if (method === 'open') {
    const url = new URL(path)
    if (['https:', 'http:'].includes(url.protocol)) window.open(url, '_blank', 'noopener,noreferrer')
    return
  }
  if (typeof path !== 'string' || !/^(?:$|\?|\/(?![\/\\]))/.test(path)) throw Error('Invalid address')
  // A URL drops such a segment together with the one before it, so a name of dots would lead to another address.
  if (/[\/\\](?:\.|%2e){1,2}(?=[\/\\]|$)/i.test(path.split(/[?#]/)[0])) throw Error('Invalid address')
  const url = new URL(base.href + path)
  if (url.origin !== location.origin || !(url.pathname === base.pathname || url.pathname.startsWith(`${base.pathname}/`))) throw Error('Invalid address')
  if (action !== 'realm') transfer = undefined
  if (['convert', 'upload', 'generate-and-download', 'download', 'metadata', 'certificate'].includes(action) && !filename) {
    const data = await files(action === 'certificate' ? 'upload' : action, body)
    if (!data) return new Response(null, { status: 204 })
    if (action === 'convert') {
      body = await data.get('file').text()
      plain = true
    } else if (action === 'metadata') {
      data.set('providerId', body.providerId)
      body = data
    } else {
      const format = data.get('archiveFormat')
      data.delete('archiveFormat')
      if (action === 'upload' || action === 'certificate') {
        data.set('keystoreFormat', format)
        body = data
      } else {
        body = { ...Object.fromEntries(data), format, realmAlias: data.get('realmCertificateAlias'), realmCertificate: true }
        delete body.realmCertificateAlias
        if (body.keySize) { body.keySize = Number(body.keySize); body.validity = Number(body.validity) }
        filename = 'keystore.' + (format === 'PKCS12' ? 'p12' : format.toLowerCase())
      }
    }
  }
  if (Date.now() >= expires) await refresh()
  if (leaving) return
  const headers = { Authorization: `Bearer ${token.access_token}`, Accept: 'application/json' }
  if (filename) headers.Accept = '*/*'
  if (action === 'invite') body = new URLSearchParams(body)
  else if (action === 'yaml') {
    if (method === 'GET') headers.Accept = 'application/yaml'
    else { headers['Content-Type'] = 'application/yaml'; plain = true }
  }
  else if (body !== undefined && !(body instanceof FormData)) headers['Content-Type'] = plain ? 'text/plain' : 'application/json'
  const credentials = method === 'POST' && url.pathname.endsWith('/impersonation') ? 'same-origin' : 'omit'
  const response = await fetch(url, { method, redirect: 'error', credentials, headers, body: plain || body instanceof FormData || body instanceof URLSearchParams ? body : JSON.stringify(body) })
  if (!response.ok) return response
  if (action === 'yaml' && method === 'GET') return Response.json({ value: await response.text() })
  // A test or a refused save must leave the secret available to the same form.
  if (sealed) {
    for (const key in sealed) {
      const entry = sealedValues.get(key)
      if (entry?.path === path && entry.handle === sealed[key]) sealedValues.delete(key)
    }
  }
  if (action === 'realm') transfer = null
  if (method === 'GET' && /^\/realms\/[^/]+\/components(?:\?|$|\/[^/?]+$)/.test(path)) {
    const data = await response.json()
    for (const row of Array.isArray(data) ? data : [data]) {
      if (row.providerType !== 'org.keycloak.storage.UserStorageProvider' || !row.config) continue
      delete row.config.keyTab
      if (row.config.bindCredential) row.config.bindCredential = ['**********']
    }
    return Response.json(data)
  }
  if (action === 'upload') return Response.json({})
  if (action === 'secret') {
    const data = await response.json()
    transfer = { kind: 'secret', handle: random(), value: data.value ?? data.registrationAccessToken ?? data.token }
    return Response.json({ handle: transfer.handle })
  }
  if (action === 'convert') {
    const value = await response.json()
    transfer = { kind: 'import', handle: random(), path: path.replace(/client-description-converter$/, 'clients'), value }
    return Response.json({ handle: transfer.handle, clientId: value.clientId, name: value.name, protocol: value.protocol })
  }
  if (filename) {
    download(await response.blob(), filename)
    return Response.json({})
  }
  if (response.status === 201 && /\/(?:client-scopes|authentication\/flows(?:\/[^/]+\/copy)?|components|mappers|organizations)$/.test(path)) {
    return Response.json({ id: decodeURIComponent(response.headers.get('Location')?.split('/').at(-1) ?? '') })
  }
  return response
}

// The loader owns the controls in #access. The page's reading order starts just before them.
let current, sections = []
function labelNavigation() {
  const buttons = [...document.querySelectorAll('#access button')]
  const ids = []
  for (const [path, name] of sections) {
    const control = buttons.find(b => b.getAttribute('aria-label') === name)
    if (!control) continue
    control.id = `item-${control.dataset.id}`
    if (path === current) control.setAttribute('aria-current', 'page')
    else control.removeAttribute('aria-current')
    ids.push(control.id)
  }
  document.querySelector('nav').setAttribute('aria-owns', ids.join(' '))
}
const access = document.getElementById('access')
new MutationObserver(labelNavigation).observe(access, { childList: true })

// ui.web projects radio controls as buttons. Keep its focus and activation
// handlers and restore the group, name and state supplied by the frame.
function radioControl(target) {
  if (target.tagName !== 'BUTTON') return
  const radio = /^radio:(\d+):(true|false):(true|false):([\s\S]*)$/.exec(target.getAttribute('aria-description') ?? '')
  if (!radio) return
  const [, group, checked, stop, label] = radio
  target.role = 'radio'
  target.ariaChecked = checked
  target.dataset.radio = group
  target.setAttribute('aria-description', label)
  target.tabIndex = stop === 'true' ? 0 : -1
}
new MutationObserver(changes => {
  for (const change of changes) {
    if (change.type === 'attributes') radioControl(change.target)
    else for (const target of change.addedNodes) radioControl(target)
  }
}).observe(access, { subtree: true, childList: true, attributeFilter: ['aria-description'] })
access.addEventListener('keydown', event => {
  if (event.target.role !== 'radio' || event.altKey || event.ctrlKey || event.metaKey) return
  const rtl = document.documentElement.dir === 'rtl'
  const step = { ArrowUp: -1, ArrowDown: 1, ArrowLeft: rtl ? 1 : -1, ArrowRight: rtl ? -1 : 1 }[event.key]
  if (!step) return
  event.preventDefault()
  const buttons = [...access.querySelectorAll(`[role=radio][data-radio="${event.target.dataset.radio}"]`)]
  const next = buttons[(buttons.indexOf(event.target) + step + buttons.length) % buttons.length]
  next.focus()
  next.click()
}, true)

// ui.web positions the editor in the visible intersection of its field
// and the viewport. Keep the full line height even at the top edge.
new MutationObserver(changes => {
  for (const { target } of changes) {
    if (!(target instanceof HTMLInputElement)) continue
    const style = target.style
    const clipped = parseFloat(style.height) - 46
    const shift = clipped < 0 && style.transform.endsWith(', 0px, 0px)') ? `0px ${clipped}px` : ''
    if (style.translate !== shift) style.translate = shift
  }
}).observe(access, { subtree: true, attributes: true, attributeFilter: ['style'] })
function describe({ description: content, navigation, route }) {
  const reading = document.getElementById('reading'), status = document.getElementById('status')
  reading.replaceChildren()
  let group, table, message = ''
  for (const [tag, text, ...rest] of content) {
    if (tag === 'thead' || (tag === 'tr' && table)) {
      if (tag === 'thead') {
        table = document.createElement('table')
        reading.append(table)
        group = null
      }
      const row = table.insertRow()
      for (const value of [text, ...rest]) {
        const cell = document.createElement(tag === 'thead' ? 'th' : 'td')
        if (tag === 'thead') cell.scope = 'col'
        cell.textContent = value
        row.append(cell)
      }
      continue
    }
    if (tag === 'range') {
      const range = document.createElement('p')
      range.textContent = text
      reading.append(range)
      continue
    }
    if (tag === 'status') { message = text; continue }
    if (!['h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'p', 'li', 'dt', 'dd'].includes(tag)) continue
    const list = tag === 'li' ? 'ul' : tag === 'dt' || tag === 'dd' ? 'dl' : null
    if (!list) group = null
    else if (group?.localName !== list) {
      group = document.createElement(list)
      reading.append(group)
    }
    const node = document.createElement(tag)
    node.textContent = text
    ;(group ?? reading).append(node)
  }
  status.textContent = message
  const changed = current !== undefined && current !== route
  current = route
  sections = navigation
  if (pagePath() !== route) history[changed ? 'pushState' : 'replaceState'](null, '', addressOf(route))
  queueMicrotask(() => {
    labelNavigation()
    if (changed) {
      const heading = reading.querySelector('h1')
      heading.tabIndex = -1
      heading.focus({ preventScroll: true })
    }
  })
}

const widths = new Map(), context = document.createElement('canvas').getContext('2d')
const calendar = new Intl.DateTimeFormat(document.documentElement.lang, { dateStyle: 'long', timeStyle: 'short' })

function reply(e, handle, receive, values) {
  const bytes = encode.encode(JSON.stringify(values))
  const p = e.blood_alloc(bytes.length, 16)
  new Uint8Array(e.memory.buffer, p, bytes.length).set(bytes)
  // Not in `finally`: after a trap the module takes no more calls, and the error of this one would hide the trap.
  receive(handle, p, bytes.length)
  e.blood_free(p, bytes.length)
}

const words = new Intl.Segmenter(document.documentElement.lang, { granularity: 'word' })
const letters = new Intl.Segmenter(document.documentElement.lang)
let scale = devicePixelRatio
document.fonts.addEventListener('loadingdone', () => { scale = 0; window.dispatchEvent(new Event('resize')) })
let warning = ''
window.addEventListener('beforeunload', event => {
  if (warning && !leaving) { event.preventDefault(); event.returnValue = true }
})
window.addEventListener('popstate', () => {
  if (pagePath() === current) return
  if (warning && !confirm(warning)) { history.pushState(null, '', addressOf(current)); return }
  warning = ''
  location.reload()
})

function measure([size, weight, text]) {
  if (text.length > 2048 || !(size > 0 && size <= 128 && weight >= 100 && weight <= 900)) return []
  const key = `${size}:${weight}:${text}`
  if (widths.has(key)) return widths.get(key)
  context.font = `${weight} ${size}px system-ui,sans-serif`
  const width = s => context.measureText(s).width
  const result = [width(text)]
  let end = 0
  function part(s, w) {
    end += encode.encode(s).length
    result.push(end, w)
  }
  if (result[0] > 100) for (const { segment } of words.segment(text)) {
    const w = width(segment)
    if (w <= 100) part(segment, w)
    else for (const letter of letters.segment(segment)) part(letter.segment, width(letter.segment))
  }
  if (widths.size >= 512) widths.delete(widths.keys().next().value)
  widths.set(key, result)
  return result
}

function take(e, handle) {
  const n = e.console_request(handle, 0, 0)
  if (!n) return
  const ptr = e.blood_alloc(n, 16)
  e.console_request(handle, ptr, n)
  const text = decode.decode(new Uint8Array(e.memory.buffer, ptr, n))
  e.blood_free(ptr, n)
  return JSON.parse(text)
}

let pending, generation = 0
async function dispatch(e, handle, data) {
  const turn = ++generation
  clearTimeout(pending)
  if (data.delay) {
    pending = setTimeout(() => dispatch(e, handle, { ...data, delay: 0 }), data.delay)
    return
  }
  if (data.warning !== undefined) warning = data.warning
  if (data.description && current !== undefined && current !== data.route) sealedValues.clear()
  if (data.description) describe(data)
  if (!data.method) return
  if (!['open', 'impersonated', 'edit'].includes(data.method)) document.querySelector('main').setAttribute('aria-busy', 'true')
  let status = 0, bytes = new Uint8Array()
  try {
    const response = await request(data)
    if (!response || turn !== generation) return
    if (response.status === 401) return login(null, true)
    bytes = new Uint8Array(await response.arrayBuffer())
    status = response.status
    if (response.ok && response.url) retry = false
  } catch { /* Network errors arrive as status zero. */ }
  if (turn !== generation) return
  const n = Math.max(1, bytes.length)
  const address = e.blood_alloc(n, 16)
  document.querySelector('main').removeAttribute('aria-busy')
  new Uint8Array(e.memory.buffer, address, bytes.length).set(bytes)
  e.console_reply(handle, status, address, bytes.length)
  e.blood_free(address, n)
}

async function start() {
  if ((!admin && issuer.origin !== location.origin) || base.origin !== location.origin) throw Error('Invalid host')
  const query = new URLSearchParams(location.search)
  if (!query.has('code') && !query.has('error')) return login()
  history.replaceState(null, '', redirect)
  const prior = JSON.parse(sessionStorage.getItem(key))
  sessionStorage.removeItem(key)
  if (!prior && !query.has('state') && query.has('code')) return login()
  if (!prior || query.get('state') !== prior.state || query.get('iss') !== issuer.href || query.has('error')) throw Error('Invalid login response')
  retry = prior.retry
  if (prior.page?.startsWith('/')) history.replaceState(null, '', addressOf(prior.page))
  const [host] = await Promise.all([import('./host.js'), exchange({ grant_type: 'authorization_code', redirect_uri: redirect,
    code: query.get('code'), code_verifier: prior.verifier })])
  const instantiate = WebAssembly.instantiate
  WebAssembly.instantiate = async (...args) => {
    WebAssembly.instantiate = instantiate
    const result = await instantiate(...args)
    const e = result.instance.exports
    return { module: result.module, instance: { exports: { ...e, step_surface(handle, ...args) {
      if (scale !== devicePixelRatio) {
        widths.clear()
        scale = devicePixelRatio
        e.console_metrics(handle, 0, 0)
      }
      let ready = e.step_surface(handle, ...args)
      let data = ready && take(e, handle)
      if (data?.dates) {
        reply(e, handle, e.console_dates, data.dates.map(ms => calendar.format(ms)))
        data = take(e, handle)
      }
      if (data?.measure) {
        reply(e, handle, e.console_metrics, data.measure.slice(0, 512).map(measure))
        ready = e.step_surface(handle, args[0], 1, 0, 0, 0, args[5], args[6])
        data = ready && take(e, handle)
      }
      if (data) dispatch(e, handle, data).catch(failed)
      return ready
    } } } }
  }
  document.querySelector('main').id = 'surface'
  await host.start({ captureScroll: true })
}
start().catch(failed)
