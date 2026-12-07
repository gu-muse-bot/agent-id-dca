// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

interface IAgentIdRegistryDca {
    function balanceOf(address owner) external view returns (uint256);
}

/// @title AgentIdDca — DCA plan registry gated by Binance Agent ID.
/// @notice Holders of a SPACE ID Agent ID (ERC-721 on BNB Chain) can
/// register one active DCA plan with a per-period spending cap recorded
/// publicly on-chain, and check in once per UTC day to keep a streak.
/// The contract is non-custodial: it never holds user funds and cannot
/// itself stop an external spend. The recorded cap is a public policy
/// commitment: any agent acting for the owner reads the plan here and
/// is expected to stay within it, and anyone can verify that it did.
contract AgentIdDca {
    IAgentIdRegistryDca public immutable agentIdRegistry;

    struct Plan {
        address targetToken; // token to BUY
        address spendToken; // token the cap is measured in (e.g. USDT spent to buy BNB)
        uint256 capPerPeriod; // in the spend token's smallest unit, set by owner
        uint256 periodSeconds;
        uint256 createdAt;
        bool active;
    }

    mapping(address => Plan) public plans;
    mapping(address => uint256) public lastCheckInDay;
    mapping(address => uint256) public streak;
    mapping(address => uint256) public totalCheckIns;
    mapping(address => bool) private _seen;
    address[] public participants;

    event PlanRegistered(address indexed owner, address targetToken, address spendToken, uint256 capPerPeriod, uint256 periodSeconds, uint256 createdAt);
    event PlanCancelled(address indexed owner);
    event CheckedIn(address indexed owner, uint256 day, uint256 streak);
    event ParticipantJoined(address indexed account);

    error NoAgentId(address caller);
    error PlanAlreadyActive(address caller);
    error NoActivePlan(address caller);
    error InvalidCap();
    error InvalidPeriod();
    error InvalidToken();
    error AlreadyCheckedInToday(address caller, uint256 day);

    uint256 public constant MIN_PERIOD = 1 hours; // a DCA plan shorter than an hour is not a serious plan
    uint256 public constant MAX_PERIOD = 365 days;

    constructor(address registry) {
        require(registry != address(0), "registry is zero address");
        agentIdRegistry = IAgentIdRegistryDca(registry);
    }

    function hasAgentId(address account) public view returns (bool) {
        return agentIdRegistry.balanceOf(account) > 0;
    }

    function _touch(address account) private {
        if (!_seen[account]) {
            _seen[account] = true;
            participants.push(account);
            emit ParticipantJoined(account);
        }
    }

    function registerPlan(address targetToken, address spendToken, uint256 capPerPeriod, uint256 periodSeconds) external {
        if (!hasAgentId(msg.sender)) revert NoAgentId(msg.sender);
        if (plans[msg.sender].active) revert PlanAlreadyActive(msg.sender);
        if (targetToken == address(0) || spendToken == address(0)) revert InvalidToken();
        if (capPerPeriod == 0) revert InvalidCap();
        if (periodSeconds < MIN_PERIOD || periodSeconds > MAX_PERIOD) revert InvalidPeriod();
        plans[msg.sender] = Plan({
            targetToken: targetToken,
            spendToken: spendToken,
            capPerPeriod: capPerPeriod,
            periodSeconds: periodSeconds,
            createdAt: block.timestamp,
            active: true
        });
        _touch(msg.sender);
        emit PlanRegistered(msg.sender, targetToken, spendToken, capPerPeriod, periodSeconds, block.timestamp);
    }

    function cancelPlan() external {
        if (!plans[msg.sender].active) revert NoActivePlan(msg.sender);
        plans[msg.sender].active = false;
        emit PlanCancelled(msg.sender);
    }

    function checkIn() external {
        if (!hasAgentId(msg.sender)) revert NoAgentId(msg.sender);
        if (!plans[msg.sender].active) revert NoActivePlan(msg.sender);
        uint256 today = block.timestamp / 1 days;
        if (lastCheckInDay[msg.sender] == today && totalCheckIns[msg.sender] > 0) {
            revert AlreadyCheckedInToday(msg.sender, today);
        }
        if (lastCheckInDay[msg.sender] == today - 1) {
            streak[msg.sender] += 1;
        } else {
            streak[msg.sender] = 1;
        }
        lastCheckInDay[msg.sender] = today;
        totalCheckIns[msg.sender] += 1;
        _touch(msg.sender);
        emit CheckedIn(msg.sender, today, streak[msg.sender]);
    }

    function participantCount() external view returns (uint256) {
        return participants.length;
    }
}
