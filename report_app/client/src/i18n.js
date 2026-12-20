import { createContext, createElement as h, useCallback, useContext, useEffect, useState } from 'react';
import en from './locales/en';
import ur from './locales/ur';

const DICTS = { en, ur };
const KEY = 'cv_lang';

const readLang = () => {
  try { return localStorage.getItem(KEY) === 'ur' ? 'ur' : 'en'; } catch { return 'en'; }
};

const Ctx = createContext({ lang: 'en', setLang: () => {}, tr: s => s });

export function I18nProvider({ children }) {
  const [lang, setLang] = useState(readLang);

  // keep <html lang> and <html dir> in sync, and remember the choice
  useEffect(() => {
    const el = document.documentElement;
    el.lang = lang;
    el.dir = lang === 'ur' ? 'rtl' : 'ltr';
    try { localStorage.setItem(KEY, lang); } catch { /* ignore */ }
  }, [lang]);

  const tr = useCallback(s => {
    if (lang === 'en' || typeof s !== 'string') return s;
    const d = DICTS[lang];
    return Object.hasOwn(d, s) ? d[s] : s;
  }, [lang]);

  return h(Ctx.Provider, { value: { lang, setLang, tr } }, children);
}

export const useI18n = () => useContext(Ctx);
export const useT = () => useContext(Ctx).tr;

// <T>Some English text</T> renders the Urdu text when Urdu is on
export function T({ children }) {
  const tr = useT();
  return typeof children === 'string' ? tr(children) : children;
}

// The EN | اردو pill
export function LangToggle({ className = '' }) {
  const { lang, setLang } = useI18n();
  const opt = (code, label) => h('button', {
    type: 'button', key: code, className: 'lang-opt' + (lang === code ? ' on' : ''),
    onClick: () => setLang(code), 'aria-pressed': lang === code
  }, label);
  return h('div', { className: 'lang-toggle ' + className, role: 'group', 'aria-label': 'Language', dir: 'ltr' },
    opt('en', 'EN'), opt('ur', 'اردو'));
}