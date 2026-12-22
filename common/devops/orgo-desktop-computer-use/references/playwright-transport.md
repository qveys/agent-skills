# Playwright entre deux conteneurs : test de transport local

1. Dans le terminal graphique ORGO puis côté agent, comparer `id`, `node -v` et `stat -c '%u %a %n' "$DIR"` sur un répertoire partagé privé autorisé. Vérifier Chrome côté bureau et `node -p "require.resolve('playwright')"` dans le projet côté agent. Un volume commun ne prouve pas que le dépôt est monté des deux côtés.
2. Pour une sonde unique, utiliser un socket Unix neuf dans un répertoire 0700, `process.umask(0o077)`. Refuser un chemin occupé. N’exposer ni port de débogage ni session Chrome personnelle. Respecter les réservations du bureau. Un socket privé par UID ne sépare pas les profils de même UID : ne pas en faire un service partagé sans contrôle d’accès.
3. Côté bureau, créer un serveur `node:net` à connexion unique. À la connexion, fermer l’écoute puis lancer Chrome graphique avec `--remote-debugging-pipe`, `--user-data-dir` temporaire unique, `--no-first-run`, `--disable-background-networking`, `about:blank` et `stdio: ['ignore','ignore','ignore','pipe','pipe']`. Relier `client.pipe(chrome.stdio[3])` et `chrome.stdio[4].pipe(client)`. Ne pas journaliser le flux. Borner l’attente et la durée du processus ; fermer sur erreur ou déconnexion.
4. Côté agent, le relais Node ouvre `net.connect(socketPath)`. Brancher `new net.Socket({fd:3,readable:true,writable:false})` vers la connexion, puis la connexion vers `new net.Socket({fd:4,readable:false,writable:true})`. Transmettre les octets sans transformation. Le pipe CDP n’est pas un WebSocket : ne pas passer le chemin Unix à `connectOverCDP`.
5. Depuis le projet, avec `relay` chemin absolu du client Node, tester :

```js
const browser = await chromium.launch({
  executablePath: process.execPath, ignoreDefaultArgs: true,
  args: [relay, '--remote-debugging-pipe'], timeout: 10000
});
try {
  const page = await browser.newPage();
  await page.setContent('<title>ORGO</title><h1>Test local</h1>');
  const pdf = await page.pdf();
  if (await page.title() !== 'ORGO' || !pdf.toString('ascii', 0, 5).startsWith('%PDF-')) throw Error('Rendu invalide');
  console.log(browser.version(), pdf.length);
} finally { await browser.close(); }
```

6. Vérifier la fermeture des deux extrémités. Tester ensuite l’entrée réelle de l’application : `setContent` ne valide ni `file://` ni les polices et images relatives, résolues dans le conteneur Chrome. Vérifier aussi le refus lorsque le relais est absent. Une sonde lancée au terminal ne valide pas le démarrage automatique, le renouvellement des sessions ni les tâches planifiées.