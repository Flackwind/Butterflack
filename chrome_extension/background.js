const HOST = 'com.flpasswordmanager.bridge';

function nativeRequest(message) {
  return new Promise((resolve) => {
    chrome.runtime.sendNativeMessage(HOST, message, (response) => {
      if (chrome.runtime.lastError) {
        resolve({error: chrome.runtime.lastError.message});
      } else {
        resolve(response || {error: 'Risposta vuota dall’app'});
      }
    });
  });
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message.type === 'get_candidates') {
    nativeRequest({type: 'get_candidates', origin: message.origin})
      .then(sendResponse);
    return true;
  }
  if (message.type === 'get_credential') {
    nativeRequest({type: 'get_credential', id: message.id})
      .then(sendResponse);
    return true;
  }
  if (message.type === 'save_credential') {
    nativeRequest(message).then(response => {
      if (response?.needs_confirmation) {
        const id = crypto.randomUUID();
        chrome.storage.session.set({[`pending_save_${id}`]: {
          request: message, groups: response.groups || []
        }}).then(() => chrome.windows.create({
          url: chrome.runtime.getURL(`save_prompt.html?id=${id}`),
          type: 'popup', width: 390, height: 330,
          focused: true
        }));
      }
      sendResponse(response);
    });
    return true;
  }
  if (message.type === 'save_confirmed') {
    nativeRequest({
      ...message.request, confirmed: true, groupIndex: message.groupIndex
    }).then(async response => {
      if (sender.tab?.windowId) {
        await chrome.windows.remove(sender.tab.windowId);
      }
      if (message.promptId) {
        await chrome.storage.session.remove(`pending_save_${message.promptId}`);
      }
      sendResponse(response);
    });
    return true;
  }
});
