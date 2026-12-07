// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title MockAgentId — testnet-only stand-in for the SPACE ID Agent ID
/// registry. Implements just enough ERC-721 surface (balanceOf + mint)
/// for AgentIdGate's documented balanceOf check. Never for mainnet.
contract MockAgentId {
    mapping(address => uint256) private _balances;
    uint256 public totalMinted;

    event Minted(address indexed to, uint256 newBalance);

    function balanceOf(address owner) external view returns (uint256) {
        require(owner != address(0), "zero address");
        return _balances[owner];
    }

    function mint(address to) external {
        require(to != address(0), "zero address");
        _balances[to] += 1;
        totalMinted += 1;
        emit Minted(to, _balances[to]);
    }
}
