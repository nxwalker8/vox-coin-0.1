require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config();

module.exports = {
  solidity: {
    version: "0.8.20",
    settings: {
      optimizer: {
        enabled: true,
        runs: 999999, // Highly optimized deployment parameters to compress runtime gas costs
      },
    },
  },
  networks: {
    hardhat: {
      forking: {
        url: process.env.PRIMARY_RPC_URL || "https://alchemy.com",
        enabled: true,
      },
    },
    mainnet: {
      url: process.env.PRIMARY_RPC_URL || "",
      accounts: process.env.SIGNER_PRIVATE_KEY !== undefined ? [process.env.SIGNER_PRIVATE_KEY] : [],
    },
  },
};
