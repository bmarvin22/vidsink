const { contextBridge, ipcRenderer } = require('electron')

contextBridge.exposeInMainWorld('vidsink', {
  action: (type, payload) => ipcRenderer.invoke('vidsink:action', { type, payload }),
  probe: (url) => ipcRenderer.invoke('vidsink:probe', { url }),
  snapshot: () => ipcRenderer.invoke('vidsink:snapshot'),
  onState: (callback) => {
    const handler = (_event, state) => callback(state)
    ipcRenderer.on('vidsink:state', handler)
    return () => ipcRenderer.removeListener('vidsink:state', handler)
  },
  onDrop: (callback) => {
    const handler = (_event, payload) => callback(payload)
    ipcRenderer.on('vidsink:dropped', handler)
    return () => ipcRenderer.removeListener('vidsink:dropped', handler)
  },
  platform: process.platform
})
