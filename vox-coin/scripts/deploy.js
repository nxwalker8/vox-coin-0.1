const hre = require("hardhat");
require("dotenv").config();

async function main() {
  const FlashArbEngine = await hre.ethers.getContractFactory("FlashArbEngine");
  const engine = await FlashArbEngine.deploy(
    process.env.AAVE_POOL_ADDRESS,
    process.env.VAULT_COLD_WALLET
  );

  await engine.waitForDeployment();
  console.log(`FlashArbEngine operational: ${await engine.getAddress()}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
