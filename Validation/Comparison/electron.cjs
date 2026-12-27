const { app, WebContentsView } = require("electron");

const [port, count] = process.argv.slice(-2).map(Number);
const profile = app.commandLine.getSwitchValue("user-data-dir");
if (!profile || !(port > 0 && port < 65536) || ![0, 1, 3, 5].includes(count)) {
  app.exit(1);
}
app.setPath("userData", profile);
app.setPath("sessionData", profile);
app.setActivationPolicy("prohibited");

const views = [];
app.whenReady().then(async () => {
  await Promise.all(Array.from({ length: count }, async (_, index) => {
    const view = new WebContentsView({
      webPreferences: {
        partition: `compare-${index}`,
        sandbox: true,
        contextIsolation: true,
        nodeIntegration: false,
        webSecurity: true,
        webviewTag: false,
      },
    });
    view.setBounds({ x: 0, y: 0, width: 450, height: 420 });
    views.push(view);
    await view.webContents.loadURL(`http://127.0.0.1:${port}/`);
    if (!await view.webContents.executeJavaScript("typeof ask === 'function'")) {
      throw new Error("Synthetic page unavailable");
    }
  }));
  process.stdout.write("READY\n");
  setTimeout(() => app.quit(), 5000);
}).catch(() => app.exit(1));
