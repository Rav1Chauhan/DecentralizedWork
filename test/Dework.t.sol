// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Dework} from "../src/Dework.sol";
import {CreateJobListingInput, JobListing} from "../src/types.sol";

contract DeworkTest is Test {
    Dework public dework;

    address public owner = makeAddr("owner");
    address public employer = makeAddr("employer");
    address public freelancer = makeAddr("freelancer");
    address public attacker = makeAddr("attacker");

    uint256 public constant JOB_PRICE = 1 ether;
    uint256 public constant DEADLINE = 7 days;

    function setUp() public {
        dework = new Dework(owner);

        vm.deal(owner, 100 ether);
        vm.deal(employer, 100 ether);
        vm.deal(freelancer, 10 ether);
        vm.deal(attacker, 10 ether);

        vm.warp(100 days);

        _registerEmployer();
        _registerFreelancer();
    }

    // HELPER FUNCTIONS

    function _registerEmployer() internal {
        vm.prank(employer);
        dework.RegisterEmployer(0, "DeWork Company");
    }

    function _registerFreelancer() internal {
        vm.prank(freelancer);
        dework.registerFreelancers("Ravi", 2, 0.01 ether);
    }

    function _createJob() internal {
        CreateJobListingInput memory input = CreateJobListingInput({
            title: "Solidity Developer",
            jobDescription: "Develop smart contracts",
            deadlineTimestamp: DEADLINE,
            fixedPriceInWei: JOB_PRICE
        });

        vm.prank(employer);
        dework.createJobListing{value: JOB_PRICE}(0, input);
    }

    // 1. PROFILE REGISTRATION TESTS

    function testRegisterFreelancer() public view {
        assertEq(dework.getNumberOfRegisteredFreelancers(), 1);
        assertEq(dework.freelancerIDToAddress(0), freelancer);
    }

    function testRegisterEmployer() public view {
        assertEq(dework.GetTotalNumberOfEmployees(), 1);
        assertEq(dework.employerIDToAddress(0), employer);
    }

    // 2. JOB CREATION TESTS

    function testCreateJobListing() public {
        _createJob();

        JobListing[] memory jobs = dework.getJobList(0);

        assertEq(jobs.length, 1);
        assertEq(jobs[0].id, 0);
        assertEq(jobs[0].title, "Solidity Developer");
        assertEq(jobs[0].jobDescription, "Develop smart contracts");
        assertEq(jobs[0].fixedPriceInWei, JOB_PRICE);

        assertTrue(jobs[0].isOpen);
        assertFalse(jobs[0].hasHiredFreelancer);
        assertFalse(jobs[0].isPaid);

        assertEq(dework.employerBalance(0), JOB_PRICE);
        assertEq(address(dework).balance, JOB_PRICE);
    }

    function testRevertWhenIncorrectJobFee() public {
        CreateJobListingInput memory input = CreateJobListingInput({
            title: "Solidity Developer",
            jobDescription: "Develop smart contracts",
            deadlineTimestamp: DEADLINE,
            fixedPriceInWei: JOB_PRICE
        });

        vm.expectRevert(
            abi.encodeWithSelector(
                Dework.Dework_IncorrectJobCreatingFee.selector,
                JOB_PRICE,
                0
            )
        );

        vm.prank(employer);
        dework.createJobListing{value: 0}(0, input);
    }

    function testRevertWhenUnauthorizedEmployerCreatesJob() public {
        CreateJobListingInput memory input = CreateJobListingInput({
            title: "Unauthorized Job",
            jobDescription: "This should not be allowed",
            deadlineTimestamp: DEADLINE,
            fixedPriceInWei: JOB_PRICE
        });

        vm.expectRevert(
            abi.encodeWithSelector(
                Dework.Dework_UnauthourizedEmployer.selector,
                0,
                attacker
            )
        );

        vm.prank(attacker);
        dework.createJobListing{value: JOB_PRICE}(0, input);
    }

    // 3. HIRING TESTS

    function testHireFreelancer() public {
        _createJob();

        vm.prank(employer);
        dework.hireFreelancer(0, 0, 0);

        JobListing[] memory jobs = dework.getJobList(0);

        assertEq(jobs[0].hiredFreelancer, 0);
        assertTrue(jobs[0].hasHiredFreelancer);
        assertFalse(jobs[0].isOpen);
    }

    function testRevertWhenUnauthorizedUserHiresFreelancer() public {
        _createJob();

        vm.expectRevert(
            abi.encodeWithSelector(
                Dework.Dework_UnauthourizedEmployer.selector,
                0,
                attacker
            )
        );

        vm.prank(attacker);
        dework.hireFreelancer(0, 0, 0);
    }

    function testRevertWhenHiringInvalidFreelancer() public {
        _createJob();

        vm.expectRevert(
            abi.encodeWithSelector(
                Dework.Dework_UnauthourizedFreelancer.selector,
                5,
                employer
            )
        );

        vm.prank(employer);
        dework.hireFreelancer(0, 5, 0);
    }

    function testRevertWhenHiringInvalidJob() public {
        vm.expectRevert(
            abi.encodeWithSelector(Dework.Dework_InvalidJobId.selector, 0, 5)
        );

        vm.prank(employer);
        dework.hireFreelancer(0, 0, 5);
    }

    // 4. ESCROW PAYMENT TESTS

    function testReleaseEscrowPayment() public {
        _createJob();

        vm.prank(employer);
        dework.hireFreelancer(0, 0, 0);

        uint256 freelancerBalanceBefore = freelancer.balance;

        vm.prank(employer);
        dework.releaseEscrowPayment(0, 0, 0);

        assertEq(freelancer.balance, freelancerBalanceBefore + JOB_PRICE);

        assertEq(dework.employerBalance(0), 0);

        JobListing[] memory jobs = dework.getJobList(0);
        assertTrue(jobs[0].isPaid);
    }

    function testLatePaymentPenalty() public {
        _createJob();

        vm.prank(employer);
        dework.hireFreelancer(0, 0, 0);

        // One full day late: 5% penalty.
        vm.warp(block.timestamp + DEADLINE + 1 days);

        uint256 freelancerBalanceBefore = freelancer.balance;

        vm.prank(employer);
        dework.releaseEscrowPayment(0, 0, 0);

        uint256 expectedPayment = 0.95 ether;

        assertEq(freelancer.balance, freelancerBalanceBefore + expectedPayment);
    }

    function testMaximumLatePaymentPenalty() public {
        _createJob();

        vm.prank(employer);
        dework.hireFreelancer(0, 0, 0);

        // More than 20 days late: penalty is capped at 100%.
        vm.warp(block.timestamp + DEADLINE + 21 days);

        uint256 freelancerBalanceBefore = freelancer.balance;

        vm.prank(employer);
        dework.releaseEscrowPayment(0, 0, 0);

        assertEq(freelancer.balance, freelancerBalanceBefore);
    }

    function testRevertWhenPaymentReleasedTwice() public {
        _createJob();

        vm.prank(employer);
        dework.hireFreelancer(0, 0, 0);

        vm.prank(employer);
        dework.releaseEscrowPayment(0, 0, 0);

        vm.expectRevert(
            abi.encodeWithSelector(Dework.Dework_JobIsAlreadyPaid.selector, 0)
        );

        vm.prank(employer);
        dework.releaseEscrowPayment(0, 0, 0);
    }

    // 5. WITHDRAWAL TESTS

    function testEmployerWithdrawsEscrowBalance() public {
        _createJob();

        uint256 employerBalanceBefore = employer.balance;

        vm.prank(employer);
        dework.withdrawAmount(0, 0.25 ether);

        assertEq(employer.balance, employerBalanceBefore + 0.25 ether);

        assertEq(dework.employerBalance(0), 0.75 ether);
    }

    function testRevertWhenWithdrawalExceedsBalance() public {
        _createJob();

        vm.expectRevert(
            abi.encodeWithSelector(
                Dework.Dework_NotEnoughBalance.selector,
                0,
                JOB_PRICE
            )
        );

        vm.prank(employer);
        dework.withdrawAmount(0, 2 ether);
    }

    // 6. OWNER TESTS

    function testOwnerCanModifyOwner() public {
        address newOwner = makeAddr("newOwner");

        vm.prank(owner);
        dework.modifyOwner(newOwner);

        assertEq(dework.owner(), newOwner);
    }

    function testRevertWhenNonOwnerModifiesOwner() public {
        address newOwner = makeAddr("newOwner");

        vm.expectRevert(Dework.Dework_NotAuthourisedOwner.selector);

        vm.prank(attacker);
        dework.modifyOwner(newOwner);
    }
}
