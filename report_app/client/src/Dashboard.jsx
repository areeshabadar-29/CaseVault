import { useEffect, useState } from 'react';
import {
    Bar,
    BarChart,
    CartesianGrid,
    Cell,
    Legend,
    Line,
    LineChart,
    Pie,
    PieChart,
    ResponsiveContainer,
    Tooltip,
    XAxis, YAxis
} from 'recharts';

const COLORS = ['#2563eb', '#16a34a', '#f59e0b', '#dc2626', '#7c3aed', '#0891b2', '#64748b'];

function Card({ title, children }) {
  return (
    <section className="card">
      <h3>{title}</h3>
      <div className="chart">{children}</div>
    </section>
  );
}

export default function Dashboard() {
  const [data, setData] = useState(null);
  const [error, setError] = useState('');

  useEffect(() => {
    fetch('/api/analytics')
      .then(r => r.json().then(j => (r.ok ? j : Promise.reject(new Error(j.error)))))
      .then(setData)
      .catch(e => setError(e.message));
  }, []);

  if (error) return <p className="error">Could not load analytics: {error}</p>;
  if (!data) return <p>Loading…</p>;

  const k = data.kpis;
  const kpis = [
    ['Open cases', k.open_cases],
    ['Unassigned cases', k.unassigned_cases],
    ['Total incidents', k.total_incidents],
    ['Evidence items', k.evidence_items],
    ['Officers on leave', k.officers_on_leave]
  ];

  return (
    <>
      <div className="kpis">
        {kpis.map(([label, value]) => (
          <div className="kpi" key={label}><span>{value}</span>{label}</div>
        ))}
      </div>

      <div className="grid">
        <Card title="Cases by status">
          <ResponsiveContainer>
            <BarChart data={data.casesByStatus}>
              <CartesianGrid strokeDasharray="3 3" />
              <XAxis dataKey="status_name" /><YAxis allowDecimals={false} /><Tooltip />
              <Bar dataKey="case_count" name="Cases" fill="#2563eb" />
            </BarChart>
          </ResponsiveContainer>
        </Card>

        <Card title="Cases opened per month">
          <ResponsiveContainer>
            <LineChart data={data.casesPerMonth}>
              <CartesianGrid strokeDasharray="3 3" />
              <XAxis dataKey="period_month" /><YAxis allowDecimals={false} /><Tooltip />
              <Line type="monotone" dataKey="cases_opened" name="Cases opened" stroke="#16a34a" strokeWidth={2} />
            </LineChart>
          </ResponsiveContainer>
        </Card>

        <Card title="Incidents by crime category">
          <ResponsiveContainer>
            <PieChart>
              <Pie data={data.incidentsByCategory} dataKey="incident_count" nameKey="category_name" outerRadius={90} label>
                {data.incidentsByCategory.map((_, i) => <Cell key={i} fill={COLORS[i % COLORS.length]} />)}
              </Pie>
              <Tooltip /><Legend />
            </PieChart>
          </ResponsiveContainer>
        </Card>

        <Card title="Evidence by disposition">
          <ResponsiveContainer>
            <BarChart data={data.evidenceByDisposition}>
              <CartesianGrid strokeDasharray="3 3" />
              <XAxis dataKey="disposition_status" /><YAxis allowDecimals={false} /><Tooltip />
              <Bar dataKey="item_count" name="Items" fill="#f59e0b" />
            </BarChart>
          </ResponsiveContainer>
        </Card>

        <Card title="Cases by station">
          <ResponsiveContainer>
            <BarChart data={data.casesByStation}>
              <CartesianGrid strokeDasharray="3 3" />
              <XAxis dataKey="station_name" /><YAxis allowDecimals={false} /><Tooltip /><Legend />
              <Bar dataKey="open_cases" name="Open" stackId="s" fill="#2563eb" />
              <Bar dataKey="closed_cases" name="Closed" stackId="s" fill="#94a3b8" />
            </BarChart>
          </ResponsiveContainer>
        </Card>

        <Card title="Officer workload (open cases)">
          <ResponsiveContainer>
            <BarChart data={data.workload}>
              <CartesianGrid strokeDasharray="3 3" />
              <XAxis dataKey="full_name" /><YAxis allowDecimals={false} /><Tooltip /><Legend />
              <Bar dataKey="primary_cases" name="Primary" stackId="w" fill="#2563eb" />
              <Bar dataKey="support_cases" name="Support" stackId="w" fill="#16a34a" />
              <Bar dataKey="cover_cases" name="Temporary cover" stackId="w" fill="#f59e0b" />
            </BarChart>
          </ResponsiveContainer>
        </Card>
      </div>
    </>
  );
}