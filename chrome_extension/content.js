function inputFields() {
  const password = document.querySelector('input[type="password"]');
  const fields = [...document.querySelectorAll('input')];
  const username = fields.find(input =>
    input !== password && (input.type === 'email' ||
      /user|email|login|account/i.test(
        `${input.name} ${input.id} ${input.autocomplete} ${input.placeholder}`)));
  if (!username && !password) return null;
  return {username, password};
}

function setInput(input, value) {
  if (!input) return;
  const setter = Object.getOwnPropertyDescriptor(
    HTMLInputElement.prototype, 'value').set;
  setter.call(input, value);
  input.dispatchEvent(new Event('input', {bubbles: true}));
  input.dispatchEvent(new Event('change', {bubbles: true}));
}

function sendExtensionMessage(message, callback = () => {}) {
  try {
    chrome.runtime.sendMessage(message, response => {
      try {
        callback(response, chrome.runtime.lastError);
      } catch (_) {
        // La scheda può contenere una vecchia copia dello script dopo un
        // aggiornamento dell'estensione. In quel caso bisogna solo ricaricarla.
      }
    });
  } catch (_) {
    // Evita l'errore "Extension context invalidated" nella pagina.
  }
}

function requestExtensionMessage(message) {
  return new Promise(resolve =>
    sendExtensionMessage(message, (response, error) =>
      resolve(error ? {error: error.message} : response)));
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message.type === 'confirm_save') {
    showSaveDialog(message.request, message.groups || []);
    return;
  }
  if (message.type === 'save_result') {
    if (message.response?.saved) removePanel();
    return;
  }
  if (message.type !== 'fill') return;
  const fields = inputFields();
  if (!fields) return sendResponse({ok: false, error: 'Campi non trovati'});
  setInput(fields.username, message.username);
  setInput(fields.password, message.password);
  sendResponse({ok: true});
});

let autofillPanel;

function showSaveDialog(request, groups) {
  document.querySelector('#flpm-save-dialog')?.remove();
  const dialog = document.createElement('div');
  dialog.id = 'flpm-save-dialog';
  dialog.style.cssText = 'position:fixed;z-index:2147483647;right:20px;top:20px;width:300px;padding:16px;background:#17171d;color:#f4f1fa;border:1px solid #635bff;border-radius:10px;box-shadow:0 6px 24px #0009;font:14px sans-serif';
  const title = document.createElement('strong');
  title.textContent = 'Salvare credenziale?';
  const info = document.createElement('div');
  info.style.cssText = 'margin:10px 0;color:#c8bfd4;word-break:break-word';
  info.textContent = `${request.title || location.hostname} — ${request.username || '(nessun username)'}`;
  const select = document.createElement('select');
  select.style.cssText = 'width:100%;padding:7px;margin-bottom:10px';
  for (const group of groups) {
    const option = document.createElement('option');
    option.value = group.index;
    option.textContent = group.name;
    select.appendChild(option);
  }
  const cancel = document.createElement('button');
  cancel.textContent = 'Non salvare';
  const save = document.createElement('button');
  save.textContent = 'Salva';
  for (const button of [cancel, save]) {
    button.style.cssText = 'padding:8px 10px;margin-left:6px;border:0;border-radius:6px;cursor:pointer';
  }
  save.style.background = '#b9a8ff';
  cancel.onclick = () => dialog.remove();
  save.onclick = () => {
    sendExtensionMessage({type: 'save_confirmed', request,
      groupIndex: Number(select.value)});
    dialog.remove();
  };
  const actions = document.createElement('div');
  actions.style.textAlign = 'right';
  actions.append(cancel, save);
  dialog.append(title, info, select, actions);
  document.documentElement.appendChild(dialog);
}

function removePanel() {
  autofillPanel?.remove();
  autofillPanel = null;
}

function showPanel(field, candidates) {
  removePanel();
  if (!candidates.length) return;
  autofillPanel = document.createElement('div');
  autofillPanel.style.cssText = [
    'position:fixed', 'z-index:2147483647', 'background:#17171d',
    'color:#f4f1fa', 'border:1px solid #635bff', 'border-radius:8px',
    'padding:6px', 'box-shadow:0 4px 16px #0008', 'font:14px sans-serif',
    'min-width:220px', 'max-width:320px'
  ].join(';');
  const rect = field.getBoundingClientRect();
  autofillPanel.style.left = `${Math.max(6, Math.min(rect.left, window.innerWidth - 326))}px`;
  autofillPanel.style.top = `${Math.min(rect.bottom + 6, window.innerHeight - 160)}px`;
  for (const candidate of candidates) {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = `${candidate.title} — ${candidate.username}`;
    button.style.cssText = 'display:block;width:100%;padding:8px;border:0;background:none;color:inherit;text-align:left;cursor:pointer;border-radius:5px';
    button.addEventListener('mouseenter', () => { button.style.background = '#302b42'; });
    button.addEventListener('mouseleave', () => { button.style.background = 'none'; });
    button.addEventListener('mousedown', event => event.preventDefault());
    button.addEventListener('click', async () => {
      const credential = await requestExtensionMessage(
          {type: 'get_credential', id: candidate.id});
      if (credential?.error) return removePanel();
      setInput(inputFields()?.username, credential.username);
      setInput(inputFields()?.password, credential.password);
      removePanel();
    });
    autofillPanel.appendChild(button);
  }
  document.documentElement.appendChild(autofillPanel);
}

let requestTimer;
document.addEventListener('focusin', event => {
  const field = event.target;
  if (!(field instanceof HTMLInputElement) ||
      !/email|text|password/i.test(field.type)) return;
  clearTimeout(requestTimer);
  requestTimer = setTimeout(() => {
    sendExtensionMessage(
      {type: 'get_candidates', origin: location.origin},
      (response, error) => {
        if (error || response?.error) return;
        showPanel(field, response?.candidates || []);
      });
  }, 100);
});

document.addEventListener('mousedown', event => {
  if (autofillPanel && !autofillPanel.contains(event.target)) removePanel();
}, true);

let lastSaved = 0;
document.addEventListener('submit', () => {
  const fields = inputFields();
  if (!fields || !fields.password.value || Date.now() - lastSaved < 1500) return;
  lastSaved = Date.now();
  sendExtensionMessage({
    type: 'save_credential',
    origin: location.origin,
    title: document.title,
    username: fields.username?.value || '',
    password: fields.password.value
  });
}, true);
