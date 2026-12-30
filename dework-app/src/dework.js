import { ethers } from 'ethers';

export const ABI = [
 "function owner() view returns (address)",
 "function modifyOwner(address)",
 "function registerFreelancers(string,uint8,uint256)",
 "function RegisterEmployer(uint256,string)",
 "function getNumberOfRegisteredFreelancers() view returns (uint256)",
 "function GetTotalNumberOfEmployees() view returns (uint256)",
 "function freelancerProfiles(uint256) view returns (uint256 id,string name,address wallet,uint8 years_,bool available,uint256 rate)",
 "function employerProfiles(uint256) view returns (uint256 id,string name,bool isHiring,address wallet)",
 "function employerIDToAddress(uint256) view returns (address)",
 "function employerBalance(uint256) view returns (uint256)",
 "function getJobList(uint256) view returns (tuple(uint256 id,string title,string jobDescription,uint256 deadlineTimestamp,bool isOpen,uint256 fixedPriceInWei,uint256 hiredFreelancer,bool hasHiredFreelancer,bool isPaid)[])",
 "function createJobListing(uint256,(string,string,uint256,uint256)) payable",
 "function hireFreelancer(uint256,uint256,uint256)",
 "function releaseEscrowPayment(uint256,uint256,uint256)",
 "function withdrawAmount(uint256,uint256)"
];

export const eth = (v) => `${ethers.formatEther(v)} ETH`;

// Same late penalty as the contract: 5% per started day
export function payout(job, now) {
  const late = now - job.deadlineTimestamp;
  if (late <= 0n) return job.fixedPriceInWei;
  let bps = ((late + 86399n) / 86400n) * 500n;
  if (bps > 10000n) bps = 10000n;
  return job.fixedPriceInWei - (job.fixedPriceInWei * bps) / 10000n;
}

export async function loadAll(c) {
  const freelancers = [];
  const count = await c.getNumberOfRegisteredFreelancers();
  for (let i = 0n; i < count; i++) freelancers.push(await c.freelancerProfiles(i));

  const employers = [];
  const total = await c.GetTotalNumberOfEmployees();
  for (let i = 0n; i < total; i++) {
    const [profile, owner, balance, jobs] = await Promise.all([
      c.employerProfiles(i), c.employerIDToAddress(i), c.employerBalance(i), c.getJobList(i),
    ]);
    employers.push({ id: i, name: profile.name, owner, balance, jobs });
  }
  const block = await c.runner.provider.getBlock('latest');
  return { freelancers, employers, now: BigInt(block.timestamp) };
}
