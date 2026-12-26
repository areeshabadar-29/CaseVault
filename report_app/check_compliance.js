// check_compliance.js - End-to-End Pakistan Police & Criminal Justice Compliance API Verification
// Run against a disposable test database (e.g. DB_NAME=casevault_test PORT=3099):
//   API_BASE=http://localhost:3099/api node check_compliance.js
const BASE = process.env.API_BASE || 'http://localhost:3000/api';
const PASS = 'Pass@1234';

async function req(method, path, token, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = 'Bearer ' + token;
  const r = await fetch(BASE + path, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined
  });
  let data = null;
  try { data = await r.json(); } catch {}
  return { status: r.status, data };
}

async function login(username) {
  const r = await req('POST', '/login', null, { username, password: PASS });
  if (r.status !== 200 || !r.data?.token) {
    throw new Error(`Login failed for ${username}: HTTP ${r.status} ${JSON.stringify(r.data)}`);
  }
  return r.data;
}

const results = [];
function check(name, ok, detail = '') {
  results.push({ name, result: ok ? 'PASS' : 'FAIL', detail });
}

(async () => {
  try {
    const [ccpo, fdo, sho, icInv, io, dspInv, spInv, digInv, adpp] = await Promise.all([
      login('ccpo.lahore'),
      login('fdo.gulberg'),
      login('tariq.mahmood'),
      login('ic.inv.gulberg'),
      login('ayesha.khan'),
      login('dsp.inv.gulberg'),
      login('imran.sheikh'),
      login('dig.inv.lahore'),
      login('adpp.lahore')
    ]);

    // 1. Official Lahore Hierarchy, Police Posts, BPS Ranks & Distinct ASP/DSP
    const hier = await req('GET', '/hierarchy', ccpo.token);
    const stations = hier.data?.stations || [];
    const circles = hier.data?.circles || [];
    const ranks = hier.data?.ranks || [];
    const posts = hier.data?.policePosts || [];
    const gulberg = stations.find(s => s.station_id === 1);
    const oldAnarkali = stations.find(s => s.station_name === 'Old Anarkali Police Station');
    const asp = ranks.find(r => r.short_code === 'ASP');
    const dsp = ranks.find(r => r.short_code === 'DSP');
    const constRank = ranks.find(r => r.short_code === 'CONST');
    check('1.1 Hierarchy returns 11 stations, 10 circles, >=5 Police Posts, 12 ranks',
      hier.status === 200 && stations.length === 11 && circles.length === 10 && posts.length >= 5 && ranks.length === 12,
      `stns=${stations.length}, circles=${circles.length}, posts=${posts.length}, ranks=${ranks.length}`);
    check('1.2 Gulberg PS is in Gulberg Circle / Model Town Division; Old Anarkali is in Mozang / Civil Lines',
      gulberg?.sub_division_name === 'Gulberg Circle' && gulberg?.division_name === 'Model Town Division' &&
      oldAnarkali?.sub_division_name === 'Mozang Circle' && oldAnarkali?.division_name === 'Civil Lines Division',
      `gulberg=${gulberg?.sub_division_name}/${gulberg?.division_name}, old=${oldAnarkali?.sub_division_name}/${oldAnarkali?.division_name}`);
    check('1.3 Distinct ASP & DSP at BPS-17 (level 6) and Constable at BPS-7',
      asp?.bps_scale === 17 && dsp?.bps_scale === 17 && asp?.rank_level === 6 && dsp?.rank_level === 6 && constRank?.bps_scale === 7,
      `ASP=${asp?.bps_scale}, DSP=${dsp?.bps_scale}, CONST=${constRank?.bps_scale}`);

    // 2. Prosecutor & Art. 18A Board Lookup Endpoints
    const prosList = await req('GET', '/prosecutors', adpp.token);
    const prosQ = await req('GET', '/prosecution/queue', adpp.token);
    const prosDenied = await req('GET', '/prosecution/queue', fdo.token);
    const boards = await req('GET', '/transfers/boards', ccpo.token);
    check('2.1 GET /prosecutors & /prosecution/queue succeed for ADPP and return 403 for Front Desk',
      prosList.status === 200 && (prosList.data || []).length >= 2 && prosQ.status === 200 && prosDenied.status === 403,
      `pros=${(prosList.data || []).length}, q=${prosQ.status}, fdo=${prosDenied.status}`);
    check('2.2 GET /transfers/boards returns all 3 Lahore Art. 18A Standing Boards (DIG_INV, CPO, IGP)',
      boards.status === 200 && (boards.data || []).length === 3 &&
      boards.data[0].competent_authority_role === 'DIG_INV' &&
      boards.data[1].competent_authority_role === 'CPO' &&
      boards.data[2].competent_authority_role === 'IGP',
      `boards=${(boards.data || []).map(b => b.competent_authority_role).join(',')}`);

    // 3. FIR Zero-Section Bypass Blocked (50601) + Valid Cognizable FIR Succeeds
    const incRes = await req('POST', '/incidents', fdo.token, {
      category_id: 1,
      area_id: 1,
      address: 'Compliance API Test — Liberty Roundabout, Gulberg III',
      occurred_at: '2026-12-10T18:30:00',
      complainant_name: 'Tariq Jamil (Synthetic Test)',
      national_id: '35202-8877665-1'
    });
    const incId = incRes.data?.incident_id;
    check('3.1 Front Desk reports new Gulberg incident and issues E-Tag receipt',
      incRes.status === 200 && Number(incId) > 0 && Boolean(incRes.data?.etag_code),
      `status=${incRes.status}, incId=${incId}, etag=${incRes.data?.etag_code}`);

    const zeroSec = await req('POST', `/incidents/${incId}/review`, sho.token, {
      outcome: 'Case Opened',
      section_ids: ''
    });
    check('3.2 NEGATIVE: SHO registering FIR with zero legal sections blocked (HTTP 400 / 50601)',
      zeroSec.status === 400 && zeroSec.data?.code === 50601,
      `status=${zeroSec.status}, code=${zeroSec.data?.code}`);

    const validFir = await req('POST', `/incidents/${incId}/review`, sho.token, {
      outcome: 'Case Opened',
      section_ids: '3',
      delay_reason: 'Complainant reported after travelling from out of station.'
    });
    const caseId = validFir.data?.case_id;
    check('3.3 SHO registers FIR with valid cognizable section (PPC 379) and delay reason',
      validFir.status === 200 && Number(caseId) > 0,
      `status=${validFir.status}, caseId=${caseId}`);

    // 4. Case Status Guardrails (50620 Bail separation, 50621 Judicial verdict separation)
    const badBailSt = await req('POST', `/cases/${caseId}/status`, sho.token, {
      new_status: 'Bail Granted', note: 'Attempting whole-case bail status'
    });
    const badConvSt = await req('POST', `/cases/${caseId}/status`, sho.token, {
      new_status: 'Convicted', note: 'Attempting police conviction status'
    });
    check('4.1 NEGATIVE: Whole-case Bail Granted status blocked (HTTP 400 / 50620)',
      badBailSt.status === 400 && badBailSt.data?.code === 50620,
      `status=${badBailSt.status}, code=${badBailSt.data?.code}`);
    check('4.2 NEGATIVE: Judicial verdict via police status endpoint blocked (HTTP 400 / 50621)',
      badConvSt.status === 400 && badConvSt.data?.code === 50621,
      `status=${badConvSt.status}, code=${badConvSt.data?.code}`);

    // 5. Remand Attribution Guardrail (50610)
    const badRemand = await req('POST', '/custody/2/remand', io.token, {
      days: 2, court_id: 1, magistrate: 'Area Magistrate', reason: 'Missing court order ref'
    });
    check('5.1 NEGATIVE: Remand without court_order_no blocked (HTTP 400 / 50610)',
      badRemand.status === 400 && badRemand.data?.code === 50610,
      `status=${badRemand.status}, code=${badRemand.data?.code}`);

    // 6. Authentic 2-Step Art. 18A Standing Board Flow on new case
    const assignRes = await req('POST', `/cases/${caseId}/assign`, icInv.token, {
      officer_id: 2, assignment_type: 'Primary'
    });
    check('6.1 In-Charge Investigation Gulberg assigns SI Ayesha Khan as Primary IO',
      assignRes.status === 200, `status=${assignRes.status}`);

    const trReq = await req('POST', `/cases/${caseId}/transfers`, sho.token, {
      requested_by_party: 'Complainant',
      reason: 'Compliance API test for Art. 18A Standing Board workflow',
      to_officer_id: 6
    });
    const tid = trReq.data?.transfer_id;
    check('6.2 SHO logs Tier-1 Art. 18A transfer application (District Standing Board -> DIG_INV)',
      trReq.status === 200 && Number(tid) > 0 && trReq.data?.board_level === 'District Standing Board',
      `status=${trReq.status}, tid=${tid}, board=${trReq.data?.board_level}`);

    const earlyDecide = await req('POST', `/transfers/${tid}/decide`, digInv.token, {
      decision: 'Rejected', decision_note: 'Deciding before board deliberation'
    });
    check('6.3 NEGATIVE: DIG Investigation cannot decide BEFORE Standing Board recommendation (50615)',
      earlyDecide.status === 400 && earlyDecide.data?.code === 50615,
      `status=${earlyDecide.status}, code=${earlyDecide.data?.code}`);

    const boardRec = await req('POST', `/transfers/${tid}/recommend`, spInv.token, {
      recommendation: 'Recommend Reject',
      recommendation_note: 'District Standing Board found investigation on track under Art. 18A(2).'
    });
    check('6.4 District Standing Board Chair (SP Imran Sheikh) records written recommendation',
      boardRec.status === 200, `status=${boardRec.status}`);

    const digOrder = await req('POST', `/transfers/${tid}/decide`, digInv.token, {
      decision: 'Rejected',
      decision_note: 'Speaking order accepting Standing Board recommendation.'
    });
    check('6.5 Competent Authority (DIG Investigation) issues Tier-1 speaking order',
      digOrder.status === 200, `status=${digOrder.status}`);

    // 7. Full 7-Stage CrPC s.173 + PCPSA 2006 Public Prosecutor Workflow (Return -> Resubmit -> Accept -> File -> Magistrate -> Judicial Disposition)
    await req('POST', `/cases/${caseId}/status`, io.token, { new_status: 'Under Investigation', note: 'Investigation formally commenced.' });
    await req('POST', `/cases/${caseId}/suspects`, io.token, { full_name: 'Accused Compliance Test', national_id: '35202-4455667-9', alias: 'Test Accused' });
    await req('POST', `/cases/${caseId}/diary`, io.token, { update_note: 'Site inspection and witness verification completed.' });
    const prepRes = await req('POST', `/cases/${caseId}/final-reports`, io.token, {
      report_type: 'Challan',
      report_stage: 'Complete',
      summary: 'Complete Challan prepared by IO Ayesha Khan under CrPC s.173.'
    });
    const repId = prepRes.data?.report_id;
    check('7.1 IO prepares Complete Challan under CrPC s.173',
      prepRes.status === 200 && Number(repId) > 0, `status=${prepRes.status}, repId=${repId}`);

    const skipFwd = await req('POST', `/final-reports/${repId}/check`, dspInv.token, {});
    check('7.2 NEGATIVE: DSP Investigation review BEFORE IC Inv forward blocked (50602)',
      skipFwd.status === 400 && skipFwd.data?.code === 50602,
      `status=${skipFwd.status}, code=${skipFwd.data?.code}`);

    const fwdRes = await req('POST', `/final-reports/${repId}/forward`, icInv.token, {});
    const chkRes = await req('POST', `/final-reports/${repId}/check`, dspInv.token, {});
    check('7.3 IC Investigation forwards & DSP Investigation Gulberg reviews Challan',
      fwdRes.status === 200 && chkRes.status === 200, `fwd=${fwdRes.status}, chk=${chkRes.status}`);

    const skipAppr = await req('POST', `/final-reports/${repId}/submit-prosecution`, icInv.token, { prosecutor_id: 1 });
    check('7.4 NEGATIVE: Submitting to Public Prosecutor BEFORE SP/DIG approval blocked (50603)',
      skipAppr.status === 400 && skipAppr.data?.code === 50603,
      `status=${skipAppr.status}, code=${skipAppr.data?.code}`);

    const apprRes = await req('POST', `/final-reports/${repId}/approve`, spInv.token, {});
    const subPros = await req('POST', `/final-reports/${repId}/submit-prosecution`, spInv.token, { prosecutor_id: 1 });
    const rev1 = subPros.data?.review_id;
    check('7.5 SP Investigation Model Town Div approves & submits Challan to ADPP Lahore',
      apprRes.status === 200 && subPros.status === 200 && Number(rev1) > 0,
      `appr=${apprRes.status}, sub=${subPros.status}, rev1=${rev1}`);

    const nonPros = await req('POST', `/prosecution/${rev1}/review`, io.token, {
      decision: 'Accepted for Filing', review_remarks: 'IO attempting self-prosecution'
    });
    const noDef = await req('POST', `/prosecution/${rev1}/review`, adpp.token, {
      decision: 'Returned for Correction', deficiencies_note: ''
    });
    check('7.6 NEGATIVE: Non-prosecutor blocked (403) & Return without defects blocked (400/50604)',
      nonPros.status === 403 && noDef.status === 400 && noDef.data?.code === 50604,
      `nonPros=${nonPros.status}, noDef=${noDef.status}/${noDef.data?.code}`);

    const retRes = await req('POST', `/prosecution/${rev1}/review`, adpp.token, {
      decision: 'Returned for Correction',
      deficiencies_note: 'Attach site plan memo and witness CNIC verification under PCPSA 2006 s.9(5).',
      review_remarks: 'Returned within 3-day statutory scrutiny window.'
    });
    const resubRes = await req('POST', `/final-reports/${repId}/resubmit-prosecution`, icInv.token, {
      correction_note: 'Site plan memo and witness CNIC verification attached.'
    });
    const rev2 = resubRes.data?.review_id;
    const accRes = await req('POST', `/prosecution/${rev2}/review`, adpp.token, {
      decision: 'Accepted for Filing',
      review_remarks: 'All deficiencies rectified; fit for trial in Judicial Magistrate court.'
    });
    check('7.7 Public Prosecutor Return (Cycle 1) -> IC Inv Resubmit (Cycle 2) -> Prosecutor Accept',
      retRes.status === 200 && resubRes.status === 200 && Number(rev2) > 0 && accRes.status === 200,
      `ret=${retRes.status}, resub=${resubRes.status}(rev2=${rev2}), acc=${accRes.status}`);

    const earlyMag = await req('POST', `/final-reports/${repId}/decision`, icInv.token, {
      decision: 'Accepted', court_id: 1, note: 'Premature magistrate order', judicial_order_no: 'JM-EARLY'
    });
    check('7.8 NEGATIVE: Magistrate order BEFORE Prosecutor files in court blocked (400/50606)',
      earlyMag.status === 400 && earlyMag.data?.code === 50606,
      `status=${earlyMag.status}, code=${earlyMag.data?.code}`);

    const fileRes = await req('POST', `/final-reports/${repId}/file-court`, adpp.token, {
      court_id: 1, court_filing_no: 'DPP-API-2026-9901', filing_note: 'Filed in Area Judicial Magistrate Court.'
    });
    const magRes = await req('POST', `/final-reports/${repId}/decision`, icInv.token, {
      decision: 'Accepted', court_id: 1, note: 'Magistrate took cognizance.', judicial_order_no: 'JM-API-2026-9901'
    });
    const dispRes = await req('POST', `/cases/${caseId}/judicial-disposition`, adpp.token, {
      disposition_status: 'Under Trial',
      court_id: 1,
      court_case_no: 'TRIAL-LHR-2026-9901',
      judgment_summary: 'Charge framed; prosecution witnesses summoned.'
    });
    check('7.9 Public Prosecutor files in court -> Magistrate Accepted -> Certified Judicial Disposition recorded',
      fileRes.status === 200 && magRes.status === 200 && dispRes.status === 200,
      `file=${fileRes.status}, mag=${magRes.status}, disp=${dispRes.status}`);

    // 8. Citizen E-Tag Tracker strictly status-only (FR-34)
    const trackRes = await req('POST', '/public/track', null, {
      etag_code: 'LHR-GLB-2026-000001',
      pin: '100001'
    });
    check('8.1 Citizen E-Tag tracker returns status-only (no IO name, rank, or hearing date — FR-34)',
      trackRes.status === 200 && trackRes.data?.etag_code === 'LHR-GLB-2026-000001' &&
      !('assigned_io_name' in trackRes.data) && !('assigned_io_rank' in trackRes.data) && !('next_court_hearing_date' in trackRes.data),
      `status=${trackRes.status}, keys=${Object.keys(trackRes.data || {}).join(',')}`);

    // 9. Phase 16 Final Integrity API Checks (Multi-Suspect, Prosecutor Ownership/Reassignment, Working Days, Historical SLA, Judicial Refs)
    const [ddpp, adppCantt] = await Promise.all([login('ddpp.lahore'), login('adpp.cantt')]);
    check('9.1 Public Prosecutor login returns Prosecution Service identity with NULL police station',
      adpp.user?.wing === 'Prosecution Service' && adpp.user?.station_name === null &&
      adpp.user?.prosecutor_rank === 'ADPP' && ddpp.user?.prosecutor_rank === 'DDPP' && adppCantt.user?.division_id === 1,
      `wing=${adpp.user?.wing}, st=${adpp.user?.station_name}, ddpp=${ddpp.user?.prosecutor_rank}`);

    const southCantt = stations.find(s => s.station_id === 8);
    check('9.2 South Cantt PS reconciled to Barki Circle (Cantt Division, Lahore Police 2024-25 Report)',
      southCantt?.sub_division_name === 'Barki Circle' && southCantt?.division_name === 'Cantt Division',
      `southCantt=${southCantt?.sub_division_name}/${southCantt?.division_name}`);

    // Create a fresh 2-suspect case to verify API-level multi-suspect disposition, prosecutor ownership/reassignment & missing order refs
    const inc2Res = await req('POST', '/incidents', fdo.token, {
      category_id: 1, area_id: 1, address: 'Phase 16 Multi-Suspect API Test',
      occurred_at: '2026-12-12T10:00:00', complainant_name: 'Complainant Multi API', national_id: '35202-7766551-1'
    });
    const fir2Res = await req('POST', `/incidents/${inc2Res.data.incident_id}/review`, sho.token, {
      outcome: 'Case Opened', section_ids: '3'
    });
    const c2 = fir2Res.data.case_id;
    await req('POST', `/cases/${c2}/assign`, icInv.token, { officer_id: 2, assignment_type: 'Primary' });
    await req('POST', `/cases/${c2}/status`, io.token, { new_status: 'Under Investigation', note: 'Multi-suspect investigation started.' });
    const s1Res = await req('POST', `/cases/${c2}/suspects`, io.token, { full_name: 'Multi Suspect One', national_id: '35202-7766552-3' });
    const s2Res = await req('POST', `/cases/${c2}/suspects`, io.token, { full_name: 'Multi Suspect Two', national_id: '35202-7766553-5' });

    // Art. 18A working-day deadline + Operations-wing rejection
    const badWingXfer = await req('POST', `/cases/${c2}/transfers`, sho.token, {
      requested_by_party: 'Complainant', reason: 'Try assigning Operations SHO as IO', to_officer_id: 1, filed_date: '2026-12-18'
    });
    const goodXfer = await req('POST', `/cases/${c2}/transfers`, sho.token, {
      requested_by_party: 'Complainant', reason: 'Working-day boundary API test', to_officer_id: 6, filed_date: '2026-12-18'
    });
    const xferDetail = await req('GET', `/cases/${c2}/transfers`, icInv.token);
    const dueStr = String(xferDetail.data?.transfers?.[0]?.due_by_date || '').slice(0, 10);
    check('9.3 Art. 18A API blocks Operations-wing incoming IO (50618) & computes 7 working days skipping Dec 25 holiday (2026-12-30)',
      badWingXfer.status === 400 && badWingXfer.data?.code === 50618 && goodXfer.status === 200 && dueStr === '2026-12-30',
      `badWing=${badWingXfer.status}/${badWingXfer.data?.code}, due=${dueStr}`);

    // Interim report + cross-division prosecutor block + unauthorized takeover block + DDPP reassignment + PCPSA s.9(6)
    const p2 = await req('POST', `/cases/${c2}/final-reports`, io.token, {
      report_type: 'Challan', report_stage: 'Interim', summary: 'Interim challan pending forensic report.'
    });
    const r2 = p2.data.report_id;
    await req('POST', `/final-reports/${r2}/forward`, icInv.token, {});
    await req('POST', `/final-reports/${r2}/check`, dspInv.token, {});
    await req('POST', `/final-reports/${r2}/approve`, spInv.token, {});

    const badDivPros = await req('POST', `/final-reports/${r2}/submit-prosecution`, spInv.token, { prosecutor_id: 3 });
    const sub2 = await req('POST', `/final-reports/${r2}/submit-prosecution`, spInv.token, { prosecutor_id: 1 });
    const rv2 = sub2.data.review_id;
    const hijack = await req('POST', `/prosecution/${rv2}/review`, ddpp.token, {
      decision: 'Accepted for Filing', interim_delay_assessment: 'Compelling - Postpone Trial', interim_delay_reasons: 'Hijack test'
    });
    const adppReas = await req('POST', `/prosecution/${rv2}/reassign`, adpp.token, { new_prosecutor_id: 2, reason: 'Junior ADPP cannot reassign' });
    const ddppReas = await req('POST', `/prosecution/${rv2}/reassign`, ddpp.token, { new_prosecutor_id: 2, reason: 'DDPP authorized takeover for multi-suspect case' });
    check('9.4 Prosecutor scope (403), silent takeover block (403), junior reassign block (403), DDPP authorized reassign (200)',
      badDivPros.status === 403 && hijack.status === 403 && adppReas.status === 403 && ddppReas.status === 200,
      `crossDiv=${badDivPros.status}, hijack=${hijack.status}, adppReas=${adppReas.status}, ddppReas=${ddppReas.status}`);

    const noS96 = await req('POST', `/prosecution/${rv2}/review`, ddpp.token, { decision: 'Accepted for Filing', review_remarks: 'No s.9(6) assessment' });
    const okS96 = await req('POST', `/prosecution/${rv2}/review`, ddpp.token, {
      decision: 'Accepted for Filing',
      interim_delay_assessment: 'Compelling - Postpone Trial',
      interim_delay_reasons: 'PFSA forensic report legitimately pending under PCPSA 2006 s.9(6).'
    });
    const file2 = await req('POST', `/final-reports/${r2}/file-court`, ddpp.token, {
      court_id: 1, court_filing_no: 'DPP-P16-2026-01'
    });
    const noOrdMag = await req('POST', `/final-reports/${r2}/decision`, ddpp.token, {
      decision: 'Accepted', court_id: 1, judicial_order_no: '', note: 'Missing judicial order no'
    });
    const okMag = await req('POST', `/final-reports/${r2}/decision`, ddpp.token, {
      decision: 'Accepted', court_id: 1, judicial_order_no: 'JM-P16-2026-01', note: 'Interim challan accepted.'
    });
    check('9.5 PCPSA s.9(6) enforced on Interim (400/50604 -> 200) & Magistrate missing order ref blocked (400/50621 -> 200)',
      noS96.status === 400 && noS96.data?.code === 50604 && okS96.status === 200 && file2.status === 200 &&
      noOrdMag.status === 400 && noOrdMag.data?.code === 50621 && okMag.status === 200,
      `noS96=${noS96.status}/${noS96.data?.code}, okS96=${okS96.status}, noOrdMag=${noOrdMag.status}/${noOrdMag.data?.code}`);

    // Multi-suspect judicial outcomes: acquit Suspect 1 -> Case MUST remain Under Trial; premature whole-case closure blocked!
    const badJudRef = await req('POST', `/cases/${c2}/judicial-disposition`, ddpp.token, {
      disposition_status: 'Acquitted', court_id: 1, court_case_no: '', judgment_summary: 'Missing court ref', participant_id: s1Res.data.participant_id
    });
    const acqS1 = await req('POST', `/cases/${c2}/judicial-disposition`, ddpp.token, {
      disposition_status: 'Acquitted', court_id: 1, court_case_no: 'JM-ORD-S1-01',
      judgment_summary: 'Suspect One acquitted under s.249-A CrPC; Suspect Two remains under trial.',
      participant_id: s1Res.data.participant_id, suspect_outcome: 'Acquitted'
    });
    const premClose = await req('POST', `/cases/${c2}/judicial-disposition`, ddpp.token, {
      disposition_status: 'Acquitted', court_id: 1, court_case_no: 'JM-ORD-EARLY',
      judgment_summary: 'Attempt premature whole-case acquittal while Suspect Two is still pending.'
    });
    const c2View = await req('GET', `/cases/${c2}`, ddpp.token);
    check('9.6 Multi-suspect judicial outcome: missing ref blocked (400), Suspect 1 Acquitted keeps case Under Trial, premature whole-case close blocked (50624)',
      badJudRef.status === 400 && acqS1.status === 200 && premClose.status === 400 && premClose.data?.code === 50624 &&
      c2View.data?.case?.status_name === 'Under Trial' && c2View.data?.case?.closed_at === null &&
      (c2View.data?.judicialDispositions || []).length === 1,
      `badRef=${badJudRef.status}, acqS1=${acqS1.status}, premClose=${premClose.status}/${premClose.data?.code}, st=${c2View.data?.case?.status_name}`);

    // Check Challan SLA endpoint preserves historical Interim compliance
    const slaRes = await req('GET', '/analytics/challan-sla', spInv.token);
    check('9.7 GET /analytics/challan-sla returns 200 with historical Interim SLA fields',
      slaRes.status === 200 && typeof slaRes.data?.summary?.compliance_pct === 'number',
      `status=${slaRes.status}, total=${slaRes.data?.summary?.total_cases}`);
  } catch (e) {
    check('FATAL RUN ERROR', false, e.message);
  }

  console.log('\n' + 'CHECK'.padEnd(88) + 'RESULT  DETAIL');
  console.log('-'.repeat(115));
  for (const r of results) {
    console.log(r.name.slice(0, 86).padEnd(88) + r.result.padEnd(8) + r.detail);
  }
  const passed = results.filter(r => r.result === 'PASS').length;
  const failed = results.filter(r => r.result === 'FAIL').length;
  console.log('-'.repeat(115));
  console.log(`COMPLIANCE API SUMMARY: ${passed} PASS, ${failed} FAIL of ${results.length} checks.\n`);
  process.exit(failed > 0 ? 1 : 0);
})();
