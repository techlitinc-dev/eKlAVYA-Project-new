import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import './index.css';

// Bundle marker — identifies the deployed build in user console pastes.
console.info('[eKlAVYA] bundle: lavender-luxury-3d-v3');

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
);
