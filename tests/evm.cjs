// Local, in-memory EVM only. JSON lines expose the read calls used by FinalizedEVM.
const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline');
const assert = require('node:assert/strict');
const ganache = require('ganache');
const solc = require('solc');
const ethers = require('ethers');

async function test() {
  const content = fs.readFileSync(path.join(__dirname, '../adapters/Anchor.sol'), 'utf8');
  const compiled = JSON.parse(solc.compile(JSON.stringify({
    language: 'Solidity', sources: {'Anchor.sol': {content}},
    settings: {evmVersion: 'shanghai', outputSelection: {'*': {'*': ['abi','evm.bytecode']}}}
  })));
  const {abi, evm} = compiled.contracts['Anchor.sol'].Anchor;
  const chain = ganache.provider({logging: {quiet: true},chain:{chainId: 1337}});
  const provider = new ethers.BrowserProvider(chain);
  const anchor = await new ethers.ContractFactory(abi,evm.bytecode.object,await provider.getSigner()).deploy();
  await anchor.waitForDeployment();
  const digest = '0x'+process.argv[2];
  const other = anchor.connect(await provider.getSigner(1));
  await assert.rejects(other.anchor.staticCall(digest), {code: 'CALL_EXCEPTION'});
  const tx = await anchor.anchor(digest);
  await tx.wait();
  await assert.rejects(anchor.anchor.staticCall(digest), {code: 'CALL_EXCEPTION'});
  console.log(JSON.stringify([await anchor.getAddress(),tx.hash]));
  for await (const line of readline.createInterface({input: process.stdin})) {
    const [method,params] = JSON.parse(line);
    assert(['eth_chainId','eth_getTransactionReceipt','eth_getBlockByNumber'].includes(method));
    console.log(JSON.stringify(await chain.request({method,params})));
  }
  await chain.disconnect();
}
test().catch(e=>{console.error(e);process.exitCode=1;});
