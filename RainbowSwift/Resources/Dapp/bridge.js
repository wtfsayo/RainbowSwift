(() => {
  window.ReactNativeWebView = {
    postMessage(serialized) {
      const message = JSON.parse(serialized);
      if (message.topic !== '> providerRequest') return;
      window.webkit.messageHandlers.__RAINBOW_PROVIDER_HANDLER__.postMessage(message.payload).then(response => {
        window.postMessage({ topic: '< providerRequest', id: message.id, payload: { response: { id: message.payload.id, ...response } } }, '*');
      }, error => {
        window.postMessage({ topic: '< providerRequest', id: message.id, payload: { response: { id: message.payload.id, error: { code: -32603, message: String(error) } } } }, '*');
      });
    }
  };
})();
