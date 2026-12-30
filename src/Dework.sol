// SPDX-License-Identifier: GPL-3.0

pragma solidity ^0.8.20;

import {
    FreelancerProfile,
    EmployerProfile,
    CreateJobListingInput,
    JobListing
} from "./types.sol";

contract Dework {
    uint256 connectFee;
    address public owner;
    uint public constant LATE_PENALITY_BPS_PER_DAY = 500;
    uint public constant BPS_DENOMINATOR = 10000;

    FreelancerProfile[] public freelancerProfiles;
    EmployerProfile[] public employerProfiles;

    mapping(uint => address) public freelancerIDToAddress;
    mapping(uint => address) public employerIDToAddress;
    mapping(uint => uint) public employerBalance;

    event FreelancerProfileRegistered(uint256 freelancerId, address caller);
    event EmployerProfileRegistered(uint256 freelancerId, address caller);

    error Dework_JobClosed(uint256 jobId);
    error Dework_IncorrectJobCreatingFee(uint expectedFee, uint actualFee);
    error Dework_UnauthourizedEmployer(uint employerId, address caller);
    error Dework_UnauthourizedFreelancer(uint256 freelancerId, address caller);
    error Dework_InvalidJobId(uint256 employerId, uint256 jobId);
    error Dework_NotEnoughBalance(uint256 employerId, uint256 employerBalance);
    error Dework_JobIsAlreadyPaid(uint256 jobId);
    error Dework_PaymentToFreelancerFailed(
        address freelancer,
        uint256 amountSent
    );
    error Dework_NotAuthourisedOwner();

    constructor(address _initialOwner) {
        owner = _initialOwner;
    }

    modifier onlyAuthourizedOwner(address newOwner) {
        if (owner != msg.sender) {
            revert Dework_NotAuthourisedOwner();
        }
        _;
    }

    modifier onlyAuthourizedEmployer(uint256 employerId) {
        address employer = employerIDToAddress[employerId];
        if (employer != msg.sender || employer == address(0)) {
            revert Dework_UnauthourizedEmployer(employerId, msg.sender);
        }
        _;
    }

    modifier validateFreelancerId(uint256 freelancerId) {
        if (
            freelancerId >= getNumberOfRegisteredFreelancers() ||
            freelancerIDToAddress[freelancerId] == address(0)
        ) {
            revert Dework_UnauthourizedFreelancer(freelancerId, msg.sender);
        }
        _;
    }

    modifier validateJobId(uint256 employerId, uint256 jobId) {
        if (jobId >= GetNumberOfCreatedJobListing(employerId)) {
            revert Dework_InvalidJobId(employerId, jobId);
        }
        _;
    }
    function getNumberOfRegisteredFreelancers() public view returns (uint256) {
        return freelancerProfiles.length;
    }

    function getFreelancerProfile(
        uint freelancerId
    ) public view returns (FreelancerProfile memory) {
        return freelancerProfiles[freelancerId];
    }

    function GetTotalNumberOfEmployees() public view returns (uint) {
        return employerProfiles.length;
    }

    function registerFreelancers(
        string memory _name,
        uint8 _yearsOfExperiense,
        uint256 _hourlyRate
    ) public {
        uint256 freelancerId = getNumberOfRegisteredFreelancers();
        FreelancerProfile memory freelancerProfile = FreelancerProfile({
            id: freelancerId,
            name: _name,
            wallet: msg.sender,
            yearsOfExperience: _yearsOfExperiense,
            isAvailableHire: true,
            hourlyRateWei: _hourlyRate
        });
        freelancerProfiles.push(freelancerProfile);
        freelancerIDToAddress[freelancerId] = msg.sender;
        emit FreelancerProfileRegistered(freelancerId, msg.sender);
    }
    function RegisterEmployer(uint EmployerId, string memory _name) public {
        EmployerProfile memory _employeeprofile = EmployerProfile({
            id: EmployerId,
            name: _name,
            isHiring: true,
            wallet: msg.sender,
            jobListing: new JobListing[](0)
        });
        employerProfiles.push(_employeeprofile);
        employerIDToAddress[EmployerId] = msg.sender;
        emit FreelancerProfileRegistered(EmployerId, msg.sender);
    }

    function GetNumberOfCreatedJobListing(
        uint employerId
    ) public view returns (uint) {
        return employerProfiles[employerId].jobListing.length;
    }

    function getEmployerProfile(
        uint employerId
    ) internal view returns (EmployerProfile storage) {
        return employerProfiles[employerId];
    }

    function createJobListing(
        uint employerId,
        CreateJobListingInput calldata jobListingInput
    ) external payable onlyAuthourizedEmployer(employerId) {
        uint fixedPriceForJob = jobListingInput.fixedPriceInWei;

        if (msg.value != fixedPriceForJob) {
            revert Dework_IncorrectJobCreatingFee(fixedPriceForJob, msg.value);
        }

        EmployerProfile storage employerProfile = getEmployerProfile(
            employerId
        );
        uint jobId = GetNumberOfCreatedJobListing(employerId);

        JobListing memory newJob = JobListing({
            id: jobId,
            title: jobListingInput.title,
            jobDescription: jobListingInput.jobDescription,
            deadlineTimestamp: block.timestamp +
                jobListingInput.deadlineTimestamp,
            isOpen: true,
            fixedPriceInWei: jobListingInput.fixedPriceInWei,
            hiredFreelancer: 0,
            hasHiredFreelancer: false,
            isPaid: false
        });
        employerBalance[employerId] += jobListingInput.fixedPriceInWei;
        employerProfile.jobListing.push(newJob);
    }

    function _requireJobIsOpen(JobListing memory job) internal pure {
        if (job.isOpen != true) {
            revert Dework_JobClosed(job.id);
        }
    }

    function getJob(
        uint employerId,
        uint jobId
    ) internal view returns (JobListing storage) {
        return employerProfiles[employerId].jobListing[jobId];
    }

    function getJobList(
        uint256 employerId
    ) external view returns (JobListing[] memory) {
        return employerProfiles[employerId].jobListing;
    }

    function hireFreelancer(
        uint employerId,
        uint freelancerId,
        uint jobId
    )
        public
        onlyAuthourizedEmployer(employerId)
        validateFreelancerId(freelancerId)
        validateJobId(employerId, jobId)
    {
        JobListing storage job = getJob(employerId, jobId);

        _requireJobIsOpen(job);

        job.hiredFreelancer = freelancerId;
        job.hasHiredFreelancer = true;
        job.isOpen = false;
    }

    function _sendPaymentToFreelancer(
        address freelancer,
        uint amountToSend
    ) public payable returns (bool) {
        (bool success, ) = freelancer.call{value: amountToSend}("");
        if (success == false) {
            revert Dework_PaymentToFreelancerFailed(freelancer, amountToSend);
        }
        return success;
    }

    function _calculatePayment(
        uint amountToSend,
        uint jobDeadlineTimestamp
    ) internal view returns (uint) {
        if (block.timestamp <= jobDeadlineTimestamp) {
            return amountToSend;
        }
        uint delayInCompletion = block.timestamp - jobDeadlineTimestamp;
        uint delayInDelays = (delayInCompletion + 1 days - 1) / 1 days;
        uint deductionBps = delayInDelays * LATE_PENALITY_BPS_PER_DAY;

        if (deductionBps > BPS_DENOMINATOR) {
            deductionBps = BPS_DENOMINATOR;
        }
        uint deductionAmount = (amountToSend * deductionBps) / BPS_DENOMINATOR;

        return amountToSend - deductionAmount;
    }

    function releaseEscrowPayment(
        uint employerId,
        uint jobId,
        uint freelancerId
    )
        public
        onlyAuthourizedEmployer(employerId)
        validateJobId(employerId, jobId)
        validateFreelancerId(freelancerId)
    {
        JobListing storage job = getJob(employerId, jobId);
        if (!job.hasHiredFreelancer || job.hiredFreelancer != freelancerId) {
            revert Dework_UnauthourizedFreelancer(freelancerId, msg.sender);
        }
        // Check if payment has already been released
        if (job.isPaid) {
            revert Dework_JobIsAlreadyPaid(job.id);
        }

        // Verify the hired freelancer
        if (!job.hasHiredFreelancer || job.hiredFreelancer != freelancerId) {
            revert Dework_UnauthourizedFreelancer(freelancerId, msg.sender);
        }

        // Check employer balance
        uint amountToSend = job.fixedPriceInWei;

        if (employerBalance[employerId] < amountToSend) {
            revert Dework_NotEnoughBalance(
                employerId,
                employerBalance[employerId]
            );
        }
        job.isPaid = true;
        employerBalance[employerId] -= amountToSend;
        uint paymentAmount = _calculatePayment(
            amountToSend,
            job.deadlineTimestamp
        );
        _sendPaymentToFreelancer(
            freelancerIDToAddress[freelancerId],
            paymentAmount
        );
    }

    function modifyOwner(
        address _newOwner
    ) external onlyAuthourizedOwner(_newOwner) {
        owner = _newOwner;
    }
    function withdrawAmount(uint employerId, uint withdrawalAmount) external {
        if (employerBalance[employerId] < withdrawalAmount) {
            revert Dework_NotEnoughBalance(
                employerId,
                employerBalance[employerId]
            );
        }
        employerBalance[employerId] -= withdrawalAmount;
        (bool success, ) = employerIDToAddress[employerId].call{
            value: withdrawalAmount
        }("");
        require(success, "Transfer failed to employer");
    }
}
