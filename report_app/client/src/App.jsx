import { useState } from 'react';
import Dashboard from './Dashboard';
import Reports from './Reports';

export default function App() {
  const [tab, setTab] = useState('dashboard');
  return (
    <div className="app">
      <header>
        <h1>CaseVault</h1>
        <nav>
          <button className={tab === 'dashboard' ? 'active' : ''} onClick={() => setTab('dashboard')}>Dashboard</button>
          <button className={tab === 'reports' ? 'active' : ''} onClick={() => setTab('reports')}>Reports</button>
        </nav>
      </header>
      <main>{tab === 'dashboard' ? <Dashboard /> : <Reports />}</main>
    </div>
  );
}