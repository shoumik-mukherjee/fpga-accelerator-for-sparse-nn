// dashboard/js/icons.js -- line icons in the silkscreen style (stroke only, 48 x 48 viewBox).
// The 10 doodle classes of the demo network plus a few guide illustrations. Exposed as window.GKICONS.
(function (root) {
  "use strict";
  const d = {
    "house":       '<path d="M8 22 24 9l16 13"/><path d="M12 19v20h24V19"/><path d="M20 39V28h8v11"/>',
    "sun":         '<circle cx="24" cy="24" r="8"/><path d="M24 5v6M24 37v6M5 24h6M37 24h6M10.6 10.6l4.2 4.2M33.2 33.2l4.2 4.2M10.6 37.4l4.2-4.2M33.2 14.8l4.2-4.2"/>',
    "fish":        '<path d="M6 24c6-9 18-11 27-3 3-3 6-5 9-6-1 4-1 14 0 18-3-1-6-3-9-6-9 8-21 6-27-3Z"/><circle cx="14" cy="22" r="1.4"/>',
    "car":         '<path d="M6 30v-6l5-8h20l7 8h4v6Z"/><circle cx="14" cy="32" r="4"/><circle cx="34" cy="32" r="4"/><path d="M14 16v8M23 16v8"/>',
    "star":        '<path d="M24 6l5.3 11.6 12.7 1.4-9.5 8.6 2.6 12.4L24 33.8 12.9 40l2.6-12.4L6 19l12.7-1.4Z"/>',
    "clock":       '<circle cx="24" cy="24" r="16"/><path d="M24 13v11l7 5"/>',
    "tree":        '<path d="M24 6c8 0 13 6 13 13s-6 11-13 11-13-4-13-11S16 6 24 6Z"/><path d="M24 30v12M20 42h8M24 34l-5-4M24 32l5-5"/>',
    "apple":       '<path d="M24 15c-4-3-14-3-14 8 0 10 7 18 11 18 1 0 2-1 3-1s2 1 3 1c4 0 11-8 11-18 0-11-10-11-14-8Z"/><path d="M24 15c0-4 1-7 4-9M26 10c3 0 6-2 7-4-4 0-6 1-7 4Z"/>',
    "flower":      '<circle cx="24" cy="19" r="4"/><path d="M24 15c-2-5 2-9 0-9s2 4 0 9M28 19c5-2 9 2 9 0s-4 2-9 0M24 23c2 5-2 9 0 9s-2-4 0-9M20 19c-5 2-9-2-9 0s4-2 9 0"/><path d="M24 32v12M24 38c-4-1-6-4-7-6M24 40c4-1 6-3 7-5"/>',
    "smiley face": '<circle cx="24" cy="24" r="16"/><circle cx="18" cy="20" r="1.6"/><circle cx="30" cy="20" r="1.6"/><path d="M16 28c4 6 12 6 16 0"/>',
    // guide illustrations
    "board":       '<rect x="5" y="10" width="38" height="28" rx="2"/><rect x="18" y="17" width="12" height="12"/><path d="M20 14v3M24 14v3M28 14v3M20 29v3M24 29v3M28 29v3"/><path d="M9 34h6M33 14h6"/>',
    "usb":         '<path d="M24 4v14"/><rect x="19" y="18" width="10" height="9" rx="1"/><path d="M22 27v6h4v-6M24 33v11"/>',
    "plug":        '<path d="M18 6v8M30 6v8"/><path d="M13 14h22v6c0 7-5 11-11 11s-11-4-11-11Z"/><path d="M24 31v11"/>',
    "pen":         '<path d="M10 38l4-12 20-20 8 8-20 20Z"/><path d="M30 10l8 8M10 38l12-4"/>',
    "chip":        '<rect x="13" y="13" width="22" height="22" rx="2"/><path d="M18 8v5M24 8v5M30 8v5M18 35v5M24 35v5M30 35v5M8 18h5M8 24h5M8 30h5M35 18h5M35 24h5M35 30h5"/><circle cx="18" cy="18" r="1.4"/>'
  };
  function icon(name, cls) {
    const body = d[name] || "";
    return `<svg class="ico ${cls || ""}" viewBox="0 0 48 48" aria-hidden="true" fill="none" stroke="currentColor" ` +
           `stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${body}</svg>`;
  }
  root.GKICONS = { icon, names: Object.keys(d) };
})(window);
