// Synthetic interoperability fixtures, generated with the original Buttercup SDK.
import { Credentials, FileDatasource, Vault, VaultFormatA, VaultFormatB, init } from 'buttercup';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';

init();
const output = resolve(process.argv[2] || '../.recovery/test-vaults');
await mkdir(output, { recursive: true });
for (const [name, Format] of [['a', VaultFormatA], ['b', VaultFormatB]]) {
  const vault = new Vault(Format);
  const parent = vault.createGroup('Parent');
  const child = parent.createGroup('Child');
  child.createEntry('Synthetic account')
    .setProperty('username', 'test@example.invalid')
    .setProperty('password', 'synthetic-password')
    .setProperty('url', 'https://example.invalid')
    .setProperty('Note', 'àè 🔒');
  const path = resolve(output, `format-${name}.bcup`);
  const source = new FileDatasource(Credentials.fromDatasource({ path }));
  await source.save(vault.format.history, Credentials.fromPassword('buttercup-test-password'));
  console.log(`Generated synthetic format ${name.toUpperCase()} vault`);
}
