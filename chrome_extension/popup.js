const status = document.getElementById('status');
const entries = document.getElementById('entries');

function message(data) {
  return new Promise(resolve => chrome.runtime.sendMessage(data, resolve));
}

chrome.tabs.query({active: true, currentWindow: true}, async tabs => {
  const tab = tabs[0];
  const response = await message({type: 'get_candidates', origin: tab.url || ''});
  if (response?.error) {
    status.textContent = response.error === 'vault_locked'
      ? 'Sblocca prima il vault nell’app.' : response.error;
    return;
  }
  const candidates = response?.candidates || [];
  status.textContent = candidates.length ? 'Scegli una credenziale:' : 'Nessuna credenziale trovata.';
  for (const candidate of candidates) {
    const item = document.createElement('div');
    item.className = 'entry';
    item.textContent = `${candidate.title} — ${candidate.username}`;
    const button = document.createElement('button');
    button.textContent = 'Compila';
    button.onclick = async () => {
      const credential = await message({type: 'get_credential', id: candidate.id});
      if (credential?.error) return (status.textContent = credential.error);
      await chrome.tabs.sendMessage(tab.id, {type: 'fill', ...credential});
      status.textContent = 'Credenziali compilate.';
    };
    item.appendChild(button); entries.appendChild(item);
  }
});
