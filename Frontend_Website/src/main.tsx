import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import './index.css';

// Bundle marker — identifies the deployed build in user console pastes.
console.info('[eKlAVYA] bundle: per-tab-auth-v4 (session-bound credentials)');

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
);
