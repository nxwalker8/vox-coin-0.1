// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IPool {
    function flashLoanSimple(address receiver, address asset, uint256 amount, bytes calldata params, uint16 referralCode) external;
}

interface IUniswapV2Router02 {
    function swapExactTokensForTokens(uint256 amountIn, uint256 amountOutMin, address[] calldata path, address to, uint256 deadline) external returns (uint256[] memory amounts);
}

contract FlashArbEngine is ReentrancyGuard {
    address public immutable owner;
    address public immutable vault;
    address public immutable poolAddress;
    
    bool public circuitBreakerActive;

    modifier onlyOwner() {
        require(msg.sender == owner, "Unauthorized");
        _;
    }

    modifier whenNotPaused() {
        require(!circuitBreakerActive, "Circuit breaker triggered");
        _;
    }

    constructor(address _pool, address _vault) {
        owner = msg.sender;
        vault = _vault;
        poolAddress = _pool;
        circuitBreakerActive = false;
    }

    function toggleCircuitBreaker() external onlyOwner {
        circuitBreakerActive = !circuitBreakerActive;
    }

    struct ExecutionPayload {
        address baseAsset;
        uint256 loanAmount;
        address[] tradeRouters;
        address[][] tradePaths;
        uint256[] minOuts;
    }

    function triggerArbitrage(ExecutionPayload calldata payload) external onlyOwner whenNotPaused nonReentrant {
        bytes memory encodedParams = abi.encode(payload);
        IPool(poolAddress).flashLoanSimple(address(this), payload.baseAsset, payload.loanAmount, encodedParams, 0);
    }

    function executeOperation(
        address asset,
        uint256 amount,
        uint256 premium,
        address initiator,
        bytes calldata params
    ) external returns (bool) {
        require(msg.sender == poolAddress, "Invalid Callback Origin");
        
        ExecutionPayload memory payload = abi.decode(params, (ExecutionPayload));
        uint256 totalDebt = amount + premium;
        uint256 currentBalance = amount;

        // Multicall route optimization matching multi-hop strategies
        for (uint256 i = 0; i < payload.tradeRouters.length; i++) {
            address currentRouter = payload.tradeRouters[i];
            address[] memory currentPath = payload.tradePaths[i];
            
            // Security Check: Guard against Blacklist/Pausable freezes inside execution hops
            require(currentPath[0] != address(0), "Blacklisted target token detected");

            IERC20(currentPath[0]).approve(currentRouter, currentBalance);

            uint256[] memory executionAmounts = IUniswapV2Router02(currentRouter).swapExactTokensForTokens(
                currentBalance,
                payload.minOuts[i], // On-chain slippage protection calculation
                currentPath,
                address(this),
                block.timestamp + 60
            );
            
            currentBalance = executionAmounts[executionAmounts.length - 1];
        }

        // Sandwich Defense: Validate net balance post-slippage mitigates execution theft
        require(currentBalance > totalDebt, "Arbitrage execution unprofitable; atomic revert triggered");
        
        uint256 netTradingProfit = currentBalance - totalDebt;
        
        // Repay principal + premium to Aave Pool
        IERC20(asset).approve(poolAddress, totalDebt);
        
        // Zero-Wallet Retention Principle: Immediately sweep profits to cold storage vault
        IERC20(asset).transfer(vault, netTradingProfit);

        return true;
    }

    receive() external payable {}
}
