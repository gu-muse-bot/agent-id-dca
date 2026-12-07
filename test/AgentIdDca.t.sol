// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {AgentIdDca} from "../src/AgentIdDca.sol";
import {MockAgentId} from "../src/MockAgentId.sol";

contract AgentIdDcaTest is Test {
    MockAgentId internal registry;
    AgentIdDca internal dca;
    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);
    address internal token = address(0x7E57); // token to BUY
    address internal spend = address(0xE57A); // token the cap is measured in

    function setUp() public {
        vm.warp(1_764_700_000); // ~02/12/2026, so day math runs near the real submission window
        registry = new MockAgentId();
        dca = new AgentIdDca(address(registry));
        registry.mint(alice);
    }

    function test_HolderRegistersPlan() public {
        vm.prank(alice);
        dca.registerPlan(token, spend, 50 ether, 1 days);
        (address t, address s, uint256 cap, uint256 period,, bool active) = dca.plans(alice);
        assertEq(t, token);
        assertEq(s, spend);
        assertEq(cap, 50 ether);
        assertEq(period, 1 days);
        assertTrue(active);
        assertEq(dca.participantCount(), 1);
    }

    function test_NonHolderCannotRegister() public {
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(AgentIdDca.NoAgentId.selector, bob));
        dca.registerPlan(token, spend, 50 ether, 1 days);
    }

    function test_ZeroCapReverts() public {
        vm.prank(alice);
        vm.expectRevert(AgentIdDca.InvalidCap.selector);
        dca.registerPlan(token, spend, 0, 1 days);
    }

    function test_InvalidPeriodBothBounds() public {
        vm.startPrank(alice);
        vm.expectRevert(AgentIdDca.InvalidPeriod.selector);
        dca.registerPlan(token, spend, 50 ether, 59 minutes);
        vm.expectRevert(AgentIdDca.InvalidPeriod.selector);
        dca.registerPlan(token, spend, 50 ether, 366 days);
        dca.registerPlan(token, spend, 50 ether, 1 hours); // lower bound is OK
        vm.stopPrank();
    }

    function test_ZeroSpendTokenReverts() public {
        vm.prank(alice);
        vm.expectRevert(AgentIdDca.InvalidToken.selector);
        dca.registerPlan(token, address(0), 50 ether, 1 days);
    }

    function test_CancelWithoutPlanReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(AgentIdDca.NoActivePlan.selector, alice));
        dca.cancelPlan();
    }

    function test_EventsEmitted() public {
        vm.expectEmit(true, false, false, true, address(dca));
        emit AgentIdDca.ParticipantJoined(alice);
        vm.expectEmit(true, false, false, true, address(dca));
        emit AgentIdDca.PlanRegistered(alice, token, spend, 50 ether, 1 days, block.timestamp);
        vm.prank(alice);
        dca.registerPlan(token, spend, 50 ether, 1 days);
        vm.expectEmit(true, false, false, true, address(dca));
        emit AgentIdDca.CheckedIn(alice, block.timestamp / 1 days, 1);
        vm.prank(alice);
        dca.checkIn();
    }

    function test_HasAgentIdView() public {
        assertTrue(dca.hasAgentId(alice));
        assertFalse(dca.hasAgentId(bob));
    }

    function test_ThreeDayStreak() public {
        vm.startPrank(alice);
        dca.registerPlan(token, spend, 50 ether, 1 days);
        dca.checkIn();
        vm.warp(block.timestamp + 1 days);
        dca.checkIn();
        vm.warp(block.timestamp + 1 days);
        dca.checkIn();
        assertEq(dca.streak(alice), 3);
        assertEq(dca.totalCheckIns(alice), 3);
        vm.stopPrank();
    }

    function test_DoubleActivePlanRevertsThenCancelAllowsNew() public {
        vm.startPrank(alice);
        dca.registerPlan(token, spend, 50 ether, 1 days);
        vm.expectRevert(abi.encodeWithSelector(AgentIdDca.PlanAlreadyActive.selector, alice));
        dca.registerPlan(token, spend, 10 ether, 7 days);
        dca.cancelPlan();
        dca.registerPlan(token, spend, 10 ether, 7 days);
        vm.stopPrank();
        (,,, uint256 period,, bool active) = dca.plans(alice);
        assertEq(period, 7 days);
        assertTrue(active);
        assertEq(dca.participantCount(), 1); // still one unique participant
    }

    function test_CheckInStreakAcrossDays() public {
        vm.startPrank(alice);
        dca.registerPlan(address(0x7E57), spend, 50 ether, 1 days);
        dca.checkIn();
        assertEq(dca.streak(alice), 1);
        vm.expectRevert(); // second check-in same day
        dca.checkIn();
        vm.warp(block.timestamp + 1 days);
        dca.checkIn();
        assertEq(dca.streak(alice), 2);
        vm.warp(block.timestamp + 3 days); // skip days -> streak resets
        dca.checkIn();
        assertEq(dca.streak(alice), 1);
        assertEq(dca.totalCheckIns(alice), 3);
        vm.stopPrank();
    }

    function test_CheckInWithoutPlanReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(AgentIdDca.NoActivePlan.selector, alice));
        dca.checkIn();
        assertEq(dca.participantCount(), 0);
    }

    function test_NonHolderCannotCheckIn() public {
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(AgentIdDca.NoAgentId.selector, bob));
        dca.checkIn();
        assertEq(dca.participantCount(), 0);
    }
}
