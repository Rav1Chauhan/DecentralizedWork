import { useEffect, useState } from 'react';
import { ethers } from 'ethers';
import { ABI, eth, payout, loadAll } from './dework.js';

const ADDRESS = '0x814E7e792E17dbdbe705e8B0bAC06CeB97133207'; // Dework on Sepolia
const short = (a) => `${a.slice(0, 6)}…${a.slice(-4)}`;
const same = (a, b) => a.toLowerCase() === b.toLowerCase();

// A small form with visible labels. fields: [key, label]
function Form({ fields, button, onSubmit, busy }) {
  const [v, setV] = useState({});
  return (
    <form onSubmit={(e) => { e.preventDefault(); onSubmit(v); }}>
      {fields.map(([key, label, attrs]) => (
        <label key={key}>{label}
          <input required {...attrs} value={v[key] || ''} onChange={(e) => setV({ ...v, [key]: e.target.value })} />
        </label>
      ))}
      <button disabled={busy}>{button}</button>
    </form>
  );
}

export default function App() {
  const [wallet, setWallet] = useState(null);
  const [data, setData] = useState(null);
  const [tab, setTab] = useState('Jobs');
  const [note, setNote] = useState({ text: '' });
  const [busy, setBusy] = useState(false);
  const fail = (e) => setNote({ text: e.shortMessage || e.message, bad: true });

  async function connect() {
    setBusy(true);
    try {
      if (!window.ethereum) throw new Error('No wallet found. Install MetaMask.');
      const eip = window.ethereum;
      await eip.request({ method: 'eth_requestAccounts' });
      await eip.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: '0xaa36a7' }] });
      const provider = new ethers.BrowserProvider(eip);
      const signer = await provider.getSigner();
      const contract = new ethers.Contract(ADDRESS, ABI, signer);
      const me = await signer.getAddress();
      const owner = await contract.owner();
      const loaded = await loadAll(contract);
      setWallet({ contract, me, owner });
      setData(loaded);
      setNote({ text: '' });
    } catch (e) { fail(e); } finally { setBusy(false); }
  }

  // Reconnect after a reload, and reload when the account or network changes
  useEffect(() => {
    const eip = window.ethereum;
    if (!eip) return;
    eip.request({ method: 'eth_accounts' }).then((a) => a.length && connect()).catch(fail);
    const reload = () => window.location.reload();
    eip.on?.('accountsChanged', reload);
    eip.on?.('chainChanged', reload);
    return () => { eip.removeListener?.('accountsChanged', reload); eip.removeListener?.('chainChanged', reload); };
  }, []);

  async function run(send) {
    setBusy(true);
    try {
      setNote({ text: 'Confirm in your wallet…' });
      const tx = await send(wallet.contract);
      if (!tx) return setNote({ text: '' });
      setNote({ text: 'Waiting for confirmation…', hash: tx.hash });
      await tx.wait();
      setData(await loadAll(wallet.contract));
      setNote({ text: 'Transaction confirmed.', hash: tx.hash });
    } catch (e) { fail(e); } finally { setBusy(false); }
  }

  const jobs = data ? data.employers.flatMap((emp) => emp.jobs.map((job) => ({ emp, job }))) : [];
  const myCompanies = data ? data.employers.filter((e) => same(e.owner, wallet.me)) : [];
  const myProfiles = data ? data.freelancers.filter((f) => same(f.wallet, wallet.me)) : [];
  const myWork = jobs.filter(({ job }) => job.hasHiredFreelancer && myProfiles.some((f) => f.id === job.hiredFreelancer));

  const card = ({ emp, job }) => (
    <Job key={`${emp.id}-${job.id}`} emp={emp} job={job} mine={same(emp.owner, wallet.me)}
      data={data} run={run} busy={busy} />
  );

  return (
    <main>
      <header>
        <h1>De UpWork</h1>
        {wallet && <span className="chip">Sepolia {short(wallet.me)}</span>}
      </header>
      {/* <p className="warn">Test money only. This contract has bugs that let anyone take deposits.</p> */}

      {!data ? (
        <section className="card">
          <h2>Hire and get paid with escrow</h2>
          <p>Employers deposit the job price when posting, then release it to the freelancer they hired.</p>
          <p className="mute">You need MetaMask and a little Sepolia test ETH.</p>
          <button onClick={connect} disabled={busy}>{busy ? 'Connecting…' : 'Connect wallet'}</button>
        </section>
      ) : (
        <>
          <nav>
            {['Jobs', 'Employer', 'Freelancer', ...(same(wallet.owner, wallet.me) ? ['Owner'] : [])].map((t) => (
              <button key={t} aria-pressed={tab === t} onClick={() => setTab(t)}>{t}</button>
            ))}
          </nav>

          {tab === 'Jobs' && (jobs.length ? jobs.map(card)
            : <p>No jobs yet. Post the first one from the Employer tab.</p>)}

          {tab === 'Employer' && (
            <>
              {myCompanies.map((emp) => <Company key={String(emp.id)} emp={emp} run={run} busy={busy} />)}
              {!myCompanies.length && (
                <section className="card">
                  <h2>Register your company</h2>
                  <Form fields={[['name', 'Company name']]} button="Register as employer" busy={busy}
                    onSubmit={({ name }) => run(async (c) => c.RegisterEmployer(await c.GetTotalNumberOfEmployees(), name))} />
                </section>
              )}
              {jobs.filter(({ emp }) => same(emp.owner, wallet.me)).map(card)}
            </>
          )}

          {tab === 'Owner' && (
            <section className="card">
              <h2>Transfer ownership</h2>
              <p>You will stop being the owner of this contract.</p>
              <Form fields={[['next', 'New owner address']]} button="Transfer ownership" busy={busy}
                onSubmit={({ next }) => run(async (c) => {
                  if (!ethers.isAddress(next)) throw new Error('Enter a valid wallet address.');
                  if (!window.confirm(`Make ${next} the owner?`)) return;
                  const tx = await c.modifyOwner(next);
                  await tx.wait();
                  setWallet({ ...wallet, owner: next });
                  setTab('Jobs');
                  return tx;
                })} />
            </section>
          )}

          {tab === 'Freelancer' && (
            <>
              {myProfiles.map((f) => (
                <section className="card" key={String(f.id)}>
                  <h2>{f.name}</h2>
                  <p>Freelancer #{String(f.id)}, {String(f.years_)} years, {eth(f.rate)} per hour</p>
                </section>
              ))}
              {!myProfiles.length && (
                <section className="card">
                  <h2>Create your profile</h2>
                  <Form fields={[['name', 'Your name'], ['years', 'Years of experience', { type: 'number', min: 0, max: 255, step: 1 }], ['rate', 'Hourly rate (ETH)']]}
                    button="Register as freelancer" busy={busy}
                    onSubmit={({ name, years, rate }) => run((c) => c.registerFreelancers(name, Number(years), ethers.parseEther(rate)))} />
                </section>
              )}
              {myProfiles.length > 0 && !myWork.length && <p>No jobs yet. An employer needs to hire you.</p>}
              {myWork.map(card)}
            </>
          )}
        </>
      )}

      {note.text && (
        <div className={note.bad ? 'toast bad' : 'toast'} role="status">
          {note.text}{' '}
          {note.hash && (
            <a href={`https://sepolia.etherscan.io/tx/${note.hash}`} target="_blank" rel="noreferrer">View on Etherscan</a>
          )}
        </div>
      )}
    </main>
  );
}

const locked = (emp) => emp.jobs.filter((j) => j.hasHiredFreelancer && !j.isPaid)
  .reduce((sum, j) => sum + j.fixedPriceInWei, 0n);

function Company({ emp, run, busy }) {
  return (
    <section className="card">
      <h2>{emp.name}</h2>
      <p>Escrow {eth(emp.balance)}. Committed to hired freelancers: {eth(locked(emp))}.</p>
      <h3>Post a job</h3>
      <Form fields={[['title', 'Job title'], ['desc', 'Description'], ['days', 'Days to deadline', { type: 'number', min: 1, step: 1 }], ['price', 'Price (ETH)']]}
        button="Post job and deposit" busy={busy}
        onSubmit={({ title, desc, days, price }) => run((c) => {
          const value = ethers.parseEther(price);
          return c.createJobListing(emp.id, [title, desc, BigInt(days) * 86400n, value], { value });
        })} />
      <h3>Withdraw</h3>
      <Form fields={[['amount', 'Amount (ETH)']]} button="Withdraw" busy={busy}
        onSubmit={({ amount }) => run((c) => {
          const wei = ethers.parseEther(amount);
          if (wei > emp.balance - locked(emp)) throw new Error('That is more than you can withdraw right now.');
          if (!window.confirm('Withdrawing can leave open jobs unfunded. Continue?')) return;
          return c.withdrawAmount(emp.id, wei);
        })} />
    </section>
  );
}

function Job({ emp, job, mine, data, run, busy }) {
  const [pick, setPick] = useState('');
  const who = job.hasHiredFreelancer ? data.freelancers[Number(job.hiredFreelancer)] : null;
  const state = job.isPaid ? 'Paid' : who ? 'Hired' : 'Open';

  return (
    <section className="card job">
      <div className="row between">
        <span className="price">{eth(job.fixedPriceInWei)}</span>
        <span className={`chip ${state}`}>{state}</span>
      </div>
      <h3>{job.title}</h3>
      <p>{job.jobDescription}</p>
      <p className="mute">{emp.name}. Due {new Date(Number(job.deadlineTimestamp) * 1000).toLocaleString()}.{who && ` Freelancer: ${who.name}.`}</p>
      {!job.isPaid && data.now > job.deadlineTimestamp && (
        <p className="warn">Past due. Payment if released now: {eth(payout(job, data.now))}.</p>
      )}
      {mine && job.isOpen && (
        <div className="row">
          <select aria-label="Freelancer" value={pick} onChange={(e) => setPick(e.target.value)}>
            <option value="">Choose a freelancer</option>
            {data.freelancers.map((f) => (
              <option key={String(f.id)} value={String(f.id)}>{f.name}, {short(f.wallet)}</option>
            ))}
          </select>
          <button disabled={busy || !pick} onClick={() => run((c) => c.hireFreelancer(emp.id, BigInt(pick), job.id))}>Hire</button>
        </div>
      )}
      {mine && who && !job.isPaid && (
        <button disabled={busy} onClick={() => run((c) => {
          const pay = payout(job, data.now);
          if (!window.confirm(`${who.name} receives about ${eth(pay)} of ${eth(job.fixedPriceInWei)}. Any late penalty stays stuck in the contract. Release?`)) return;
          return c.releaseEscrowPayment(emp.id, job.id, job.hiredFreelancer);
        })}>Release payment</button>
      )}
    </section>
  );
}
