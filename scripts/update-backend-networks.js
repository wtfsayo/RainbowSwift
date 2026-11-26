#!/usr/bin/env node
// Mirrors rainbow/scripts/networks.js and src/features/network/api/backendNetworksQuery.js.
const fs = require('node:fs');
const path = require('node:path');

const query = `query getNetworks($device: Device!, $includeTestnets: Boolean!) {
  networks(device: $device, includeTestnets: $includeTestnets) {
    id name label colors { light dark } icons { badgeURL } internal testnet opStack
    defaultExplorer { url label transactionURL tokenURL }
    defaultRPC { enabledDevices url }
    gasUnits { basic { approval swap swapPermit eoaTransfer tokenTransfer } wrapped { wrap unwrap } }
    nativeAsset { address name symbol decimals iconURL colors { primary fallback shadow } }
    nativeWrappedAsset { address name symbol decimals iconURL colors { primary fallback shadow } }
    enabledServices {
      meteorology { enabled } notifications { enabled }
      swap { enabled swap swapExactOutput bridge bridgeExactOutput }
      addys { approvals transactions assets positions interactionsWith }
      tokenSearch { enabled } nftProxy { enabled } sponsorship { enabled }
      simulation { enabled bulk } launcher { v1 { enabled contractAddress } }
    }
  }
}`;

async function main() {
  const baseURL = process.env.METADATA_BASE_URL || 'https://metadata.p.rainbow.me';
  const response = await fetch(`${baseURL}/v1/graph`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ query, variables: { device: 'APP', includeTestnets: true } }),
  });
  if (!response.ok) throw new Error(`Network metadata request failed: ${response.status}`);
  const { data, errors } = await response.json();
  if (errors?.length || !Array.isArray(data?.networks)) throw new Error('Invalid network metadata response');
  fs.writeFileSync(path.join(__dirname, '../RainbowSwift/Services/Platform/BackendNetworksSnapshot.json'), JSON.stringify(data));
}

main().catch(error => { console.error(error.message); process.exitCode = 1; });
