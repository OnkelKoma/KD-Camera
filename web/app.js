/* KD-Camera · viewfinder, capture and photo viewer · Koma Development */
(() => {
'use strict';
const $ = (s) => document.querySelector(s);
const RES = (window.GetParentResourceName && GetParentResourceName()) || 'kd_camera';
const post = (ev, d) => fetch(`https://${RES}/${ev}`, { method: 'POST', body: JSON.stringify(d || {}) }).then((r) => r.json()).catch(() => null);
const S = { loc: {}, style: 'photo', zoom: [1, 10], photo: { width: 1280, quality: 0.85, thumb: 192 }, flash: 'auto', count: 0, tc0: 0, photoSlot: null };
const L = (k) => S.loc[k] || k;

/* ═════════════════════════════════════════════════════
 * Game view → canvas. FiveM binds the game frame to a WebGL texture
 * when it gets this exact parameter sequence (same trick screenshot-basic uses).
 * ═════════════════════════════════════════════════════ */
const GameView = (() => {
    let gl = null, prog = null, canvas = null;
    function init() {
        canvas = $('#gameCanvas');
        canvas.width = innerWidth; canvas.height = innerHeight;
        gl = canvas.getContext('webgl', { antialias: false, depth: false, stencil: false, alpha: false, preserveDrawingBuffer: true, failIfMajorPerformanceCaveat: false });
        if (!gl) return false;
        const vs = 'attribute vec2 p; attribute vec2 t; varying vec2 uv; void main(){ gl_Position = vec4(p, 0.0, 1.0); uv = t; }';
        const fs = 'precision mediump float; varying vec2 uv; uniform sampler2D tex; void main(){ gl_FragColor = texture2D(tex, uv); }';
        const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return s; };
        prog = gl.createProgram();
        gl.attachShader(prog, sh(gl.VERTEX_SHADER, vs)); gl.attachShader(prog, sh(gl.FRAGMENT_SHADER, fs));
        gl.linkProgram(prog); gl.useProgram(prog);

        const tex = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, tex);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 255, 255]));
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.MIRRORED_REPEAT);
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
        gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

        const buf = (data, name) => {
            const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b);
            gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(data), gl.STATIC_DRAW);
            const loc = gl.getAttribLocation(prog, name); gl.enableVertexAttribArray(loc);
            gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
        };
        buf([-1, -1, 1, -1, -1, 1, 1, 1], 'p');
        buf([0, 0, 1, 0, 0, 1, 1, 1], 't');
        gl.uniform1i(gl.getUniformLocation(prog, 'tex'), 0);
        return true;
    }
    return {
        grab() {
            if (!gl && !init()) return null;
            if (canvas.width !== innerWidth || canvas.height !== innerHeight) { canvas.width = innerWidth; canvas.height = innerHeight; }
            gl.viewport(0, 0, canvas.width, canvas.height);
            gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
            return canvas;
        },
    };
})();

function scaled(src, w, q) {
    const h = Math.round(w * (src.height / src.width));
    const c = document.createElement('canvas'); c.width = w; c.height = h;
    const g = c.getContext('2d'); g.imageSmoothingQuality = 'high';
    g.drawImage(src, 0, 0, w, h);
    return { url: c.toDataURL('image/jpeg', q), w, h };
}

/* ═════════════════════════════════════════════════════
 * Sounds (synthesised, no files)
 * ═════════════════════════════════════════════════════ */
let actx = null;
function noise(t, dur, freq, gain) {
    const len = Math.floor(actx.sampleRate * dur), b = actx.createBuffer(1, len, actx.sampleRate), d = b.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 3);
    const s = actx.createBufferSource(), f = actx.createBiquadFilter(), g = actx.createGain();
    s.buffer = b; f.type = 'bandpass'; f.frequency.value = freq; f.Q.value = 1.2; g.gain.value = gain;
    s.connect(f); f.connect(g); g.connect(actx.destination); s.start(t);
}
function shutterSound(flash) {
    try {
        actx = actx || new AudioContext();
        const t = actx.currentTime;
        noise(t, 0.035, 3200, 0.5);
        noise(t + 0.075, 0.05, 1800, 0.38);
        if (flash) {   // flash recharge whine
            const o = actx.createOscillator(), g = actx.createGain();
            o.frequency.setValueAtTime(2200, t + 0.15); o.frequency.exponentialRampToValueAtTime(6800, t + 1.1);
            g.gain.setValueAtTime(0.0001, t + 0.15); g.gain.exponentialRampToValueAtTime(0.025, t + 0.3); g.gain.exponentialRampToValueAtTime(0.0001, t + 1.15);
            o.connect(g); g.connect(actx.destination); o.start(t + 0.15); o.stop(t + 1.2);
        }
    } catch (e) {}
}

/* ═════════════════════════════════════════════════════
 * Hints & viewfinder
 * ═════════════════════════════════════════════════════ */
const k = (key, label) => `<div><kbd>${key}</kbd>${label}</div>`;
function holdHints() { $('#hold').innerHTML = k(L('key_rmb'), L('hold_view')) + k('X', L('hold_away')); }
function viewHints(flash) {
    $('#hints').innerHTML = k(L('key_lmb'), L('hint_shoot')) + k(L('key_scroll'), L('hint_zoom')) + (flash ? k('G', L('hint_flash')) : '') + k('H', L('hint_grid')) + k(L('key_rmb'), L('hint_back'));
}
function flashLabel() {
    if (S.flash === false) return '';
    return `⚡ ${L('flash_' + S.flash)}`;
}
function renderFlash() {
    $('#bcFlash').textContent = flashLabel();
    $('#phFlash').textContent = flashLabel();
    $('#phFlashTop').textContent = S.flash === false ? '' : S.flash === 'off' ? '⚡̸' : '⚡';
}
let tcTimer = null;
function startTimecode() {
    S.tc0 = performance.now();
    clearInterval(tcTimer);
    tcTimer = setInterval(() => {
        const ms = performance.now() - S.tc0, f = Math.floor((ms % 1000) / 40), s = Math.floor(ms / 1000);
        const p = (n) => String(n).padStart(2, '0');
        $('#tc').textContent = `${p(Math.floor(s / 3600))}:${p(Math.floor(s / 60) % 60)}:${p(s % 60)}:${p(f)}`;
    }, 40);
}
let moving = false, focusDist = null;
function renderAf() {
    const af = $('#af');
    af.classList.toggle('hunting', moving);
    af.classList.toggle('locked', !moving && focusDist != null);
    const txt = focusDist == null ? '∞' : focusDist < 100 ? `${focusDist.toFixed(1)} m` : `${Math.round(focusDist)} m`;
    $('#phFocus').textContent = txt;
    $('#bcFocus').textContent = txt;
}

/* ═════════════════════════════════════════════════════
 * Capture
 * ═════════════════════════════════════════════════════ */
function capture(flash) {
    const vf = $('#vf');
    vf.classList.add('capturing');                      // keep the overlay out of the picture
    requestAnimationFrame(() => requestAnimationFrame(() => {
        let data = null, thumb = null, w = 0, h = 0;
        try {
            const src = GameView.grab();
            if (src) {
                const full = scaled(src, Math.min(S.photo.width, src.width), S.photo.quality);
                data = full.url; w = full.w; h = full.h;
                thumb = scaled(src, S.photo.thumb, 0.6).url;
            }
        } catch (e) { data = null; }
        vf.classList.remove('capturing');
        const sh = $('#shutter'); sh.classList.remove('snap'); void sh.offsetWidth; sh.classList.add('snap');
        if (flash) { const f = $('#flashfx'); f.classList.remove('fire'); void f.offsetWidth; f.classList.add('fire'); }
        shutterSound(flash);
        S.count++; $('#phCount').textContent = S.count;
        post('captured', data ? { data, thumb, w, h } : {});
    }));
}

let savedT = null;
function showSaved(thumb) {
    const el = $('#saved');
    $('#savedImg').src = thumb || '';
    $('#savedTxt').textContent = L('saved');
    el.classList.add('show');
    clearTimeout(savedT); savedT = setTimeout(() => el.classList.remove('show'), 2600);
}

/* ═════════════════════════════════════════════════════
 * Viewer
 * ═════════════════════════════════════════════════════ */
let captionSaved = '';
function openViewer(p) {
    const v = $('#viewer');
    v.classList.remove('hidden');
    v.classList.toggle('readonly', !p.own);
    S.photoSlot = p.slot;
    $('#vImg').src = p.data;
    const inp = $('#vCaption');
    inp.placeholder = L('v_caption');
    inp.value = p.caption || ''; captionSaved = inp.value;
    $('#vCaptionRo').textContent = p.caption || '';
    $('#vShown').textContent = p.shownBy ? L('shown_by').replace('%s', p.shownBy) : '';
    $('#lTaken').textContent = L('v_taken'); $('#vTaken').textContent = p.taken || '';
    $('#lBy').textContent = L('v_by'); $('#vBy').textContent = p.by || '';
    $('#lWhere').textContent = L('v_where'); $('#vWhere').textContent = p.street || '—';
    $('#vShow').textContent = L('v_show');
    $('#vClose').textContent = L('v_close');
    $('#print').style.transform = `rotate(${(Math.random() * 3 - 1.5).toFixed(2)}deg)`;
}
function saveCaption() {
    const v = $('#vCaption').value.trim();
    if (S.photoSlot == null || v === captionSaved) return;
    captionSaved = v;
    post('caption', { slot: S.photoSlot, text: v });
}
function closeViewer() {
    if ($('#viewer').classList.contains('hidden')) return;
    saveCaption();
    $('#viewer').classList.add('hidden');
    S.photoSlot = null;
    post('closePhoto');
}
document.addEventListener('click', (e) => {
    const a = e.target.closest('[data-act]'); if (!a) return;
    if (a.dataset.act === 'close') closeViewer();
    if (a.dataset.act === 'show') { saveCaption(); post('showNearest', { slot: S.photoSlot }).then((r) => { if (r && r.ok) closeViewer(); }); }
});
document.addEventListener('keydown', (e) => {
    if ($('#viewer').classList.contains('hidden')) return;
    if (e.key === 'Escape') closeViewer();
    if (e.key === 'Enter' && document.activeElement === $('#vCaption')) { saveCaption(); $('#vCaption').blur(); }
});

/* ═════════════════════════════════════════════════════
 * Messages
 * ═════════════════════════════════════════════════════ */
const H = {
    hold(m) {
        if (m.loc) S.loc = m.loc;
        holdHints();
        $('#hold').classList.toggle('show', !!m.on);
    },
    view(m) {
        Object.assign(S, { style: m.style || 'photo', zoom: m.zoom || [1, 10], flash: m.flash, photo: m.photo || S.photo });
        const vf = $('#vf');
        vf.className = S.style;
        renderFlash(); viewHints(m.flash !== false);
        $('#phCount').textContent = S.count;
        moving = false; focusDist = null; renderAf();
        H.u({ mag: S.zoom[0] });
        startTimecode();
    },
    unview() { $('#vf').classList.add('hidden'); clearInterval(tcTimer); },
    u(m) {
        const [a, b] = S.zoom;
        const pct = Math.max(0, Math.min(1, Math.log(m.mag / a) / Math.log(b / a))) * 100;
        $('#rk').style.left = `calc(${pct}% - .2vh)`;
        $('#bcMag').textContent = m.mag.toFixed(1) + '×';
        $('#phZoom').style.bottom = `calc(${pct}% - .22vh)`;
        $('#phMm').textContent = Math.round(24 * m.mag) + ' mm';
        $('#bcIris').textContent = 'F' + (2.8 + pct / 100 * 2.8).toFixed(1);
        if (m.moving !== undefined && m.moving !== moving) { moving = m.moving; renderAf(); }
    },
    focus(m) { focusDist = m.dist ?? null; renderAf(); },
    flash(m) { S.flash = m.mode; renderFlash(); },
    grid(m) { $('#vf').classList.toggle('show-grid', !!m.on); },
    capture(m) { capture(!!m.flash); },
    saved(m) { showSaved(m.thumb); },
    photo(m) { if (m.loc) S.loc = m.loc; openViewer(m.photo); },
};
window.addEventListener('message', (e) => {
    const m = e.data;
    if (m && m.a && H[m.a]) H[m.a](m);
});

/* Browser preview: web/index.html?preview=photo|broadcast|viewer&bg=... */
const q = new URLSearchParams(location.search);
if (q.get('preview')) {
    document.body.style.background = `#333 url(${q.get('bg') || ''}) center/cover`;
    const da = q.get('lang') !== 'en';
    S.loc = da
        ? { hold_view: 'Søger', hold_away: 'Læg væk', hint_shoot: 'Tag billede', hint_zoom: 'Zoom', hint_flash: 'Blitz', hint_grid: 'Gitter', hint_back: 'Sænk', key_lmb: 'VENSTREKLIK', key_rmb: 'HØJREKLIK', key_scroll: 'SCROLL', flash_auto: 'AUTO', flash_on: 'TIL', flash_off: 'FRA', saved: 'Billedet er gemt i dit inventar', v_caption: 'Skriv på bagsiden…', v_show: 'Vis til nærmeste', v_close: 'Luk', v_taken: 'Taget', v_by: 'Af', v_where: 'Hvor', shown_by: '%s viser dig et billede' }
        : { hold_view: 'Viewfinder', hold_away: 'Put away', hint_shoot: 'Take photo', hint_zoom: 'Zoom', hint_flash: 'Flash', hint_grid: 'Grid', hint_back: 'Lower', key_lmb: 'LMB', key_rmb: 'RMB', key_scroll: 'SCROLL', flash_auto: 'AUTO', flash_on: 'ON', flash_off: 'OFF', saved: 'Photo saved to your inventory', v_caption: 'Write on the back…', v_show: 'Show to nearest', v_close: 'Close', v_taken: 'Taken', v_by: 'By', v_where: 'Where', shown_by: '%s shows you a photo' };
    const mode = q.get('preview');
    if (mode === 'viewer') {
        openViewer({ own: true, slot: 1, data: q.get('bg'), caption: q.get('cap') || (da ? 'Vinewood, aftenen før det hele gik galt' : 'Vinewood, the night before it all went wrong'), taken: '27/11/2026 22:41', by: 'Mads Holm', street: 'Vinewood Blvd, Downtown Vinewood' });
    } else {
        H.view({ style: mode, zoom: mode === 'broadcast' ? [1, 20] : [1, 10], flash: 'auto' });
        S.count = 12; $('#phCount').textContent = 12;
        H.u({ mag: mode === 'broadcast' ? 4.2 : 3.5, moving: false });
        H.focus({ dist: 38.4 });
        if (q.get('grid')) H.grid({ on: true });
        if (q.get('saved')) setTimeout(() => showSaved(q.get('bg')), 200);
    }
}
})();
