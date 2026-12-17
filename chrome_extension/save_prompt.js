const params = new URLSearchParams(location.search);
const promptId = params.get('id');
const info = document.getElementById('info');
const group = document.getElementById('group');
const status = document.getElementById('status');
let pending;

async function load() {
  if (!promptId) return (status.textContent = 'Richiesta non valida.');
  const key = `pending_save_${promptId}`;
  const stored = await chrome.storage.session.get(key);
  pending = stored[key];
  if (!pending) return (status.textContent = 'Richiesta scaduta.');
  const request = pending.request;
  info.textContent = `${request.title || location.hostname} — ${request.username || '(nessun username)'}`;
  for (const item of pending.groups) {
    const option = document.createElement('option');
    option.value = item.index;
    option.textContent = item.name;
    group.appendChild(option);
  }
}

document.getElementById('cancel').onclick = async () => {
  await chrome.storage.session.remove(`pending_save_${promptId}`);
  window.close();
};
document.getElementById('save').onclick = async () => {
  if (!pending) return;
  document.getElementById('save').disabled = true;
  const response = await new Promise(resolve => chrome.runtime.sendMessage({
    type: 'save_confirmed', request: pending.request,
    groupIndex: Number(group.value), promptId
  }, resolve));
  if (!response?.saved) {
    status.textContent = response?.error || 'Salvataggio non riuscito.';
    document.getElementById('save').disabled = false;
  } else {
    window.close();
  }
};
load();
