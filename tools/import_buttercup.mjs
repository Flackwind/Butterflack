import { Credentials, FileDatasource, Vault, init } from "buttercup";

const request = JSON.parse(await new Promise((resolve, reject) => {
  let data = "";
  process.stdin.setEncoding("utf8");
  process.stdin.on("data", chunk => data += chunk);
  process.stdin.on("end", () => resolve(data));
  process.stdin.on("error", reject);
}));

try {
  init();
  // Buttercup keeps datasource configuration and vault-decryption
  // credentials separate. The former identifies the file; the latter grants
  // the vault-decrypt purpose and contains the master password.
  const datasourceCredentials = Credentials.fromDatasource({ path: request.path });
  const datasource = new FileDatasource(datasourceCredentials);
  const vaultCredentials = Credentials.fromPassword(request.password);
  const loaded = await datasource.load(vaultCredentials);
  // The loaded result carries the detected format. Format A (used by many
  // .bcup exports) contains a command history, while Format B expects a
  // single raw-state command. Let Buttercup use the format it detected.
  const vault = Vault.createFromHistory(loaded.history, loaded.Format);
  const groups = [];
  const visitGroup = (group, parent = "") => {
    const name = parent ? `${parent} / ${group.getTitle()}` : group.getTitle();
    groups.push({
      name,
      entries: group.getEntries().map(entry => {
      const properties = entry.getProperty() ?? {};
      const { title = "Senza titolo", username = "", password = "", url = "", ...customFields } = properties;
      return { title, username, password, url, customFields };
      })
    });
    for (const child of group.getGroups()) visitGroup(child, name);
  };
  for (const group of vault.getGroups()) visitGroup(group);
  process.stdout.write(JSON.stringify({ groups }));
} catch (error) {
  process.stderr.write(error?.message ?? String(error));
  process.exitCode = 1;
}
