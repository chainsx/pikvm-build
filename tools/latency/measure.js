// Run in the foreground PiKVM /kvm/ page with pattern.py visible on the HDMI host.
// offsetMs = source wall clock minus browser wall clock. No frame leaves the page.
// Opt in to mouse echoes only on an isolated fullscreen test desktop.
(async function measure(seconds = 15, offsetMs = 0, testMouse = false) {
    const id = {media: 'canvas', janus: 'video', mjpeg: 'image'}[localStorage['stream.mode']];
    const source = document.getElementById('stream-' + id);
    if (!source) throw Error('Open a video stream first');
    if (testMouse) {
        const {result} = await (await fetch('/api/hid')).json();
        if (!result?.mouse?.absolute || !result.mouse.online || result.busy) {
            throw Error('An available absolute USB mouse is required');
        }
    }
    const canvas = document.createElement('canvas');
    canvas.width = 32;
    canvas.height = 1;
    const ctx = canvas.getContext('2d', {willReadFrequently: true});
    const start = performance.now();
    const times = [];
    const echoes = [];
    // Optional WebRTC diagnostics. All of these stamps use the browser's
    // local time origin. They are portions of, not additions to, video age.
    const submit = [], decode = [], display = [];
    if (id === 'video' && source.requestVideoFrameCallback) {
        const frame = (_, meta) => {
            if (performance.now() - start >= seconds * 1000) return;
            if (Number.isFinite(meta.receiveTime)) {
                submit.push(meta.presentationTime - meta.receiveTime);
                display.push(meta.expectedDisplayTime - meta.receiveTime);
            }
            if (Number.isFinite(meta.processingDuration)) decode.push(1000 * meta.processingDuration);
            source.requestVideoFrameCallback(frame);
        };
        source.requestVideoFrameCallback(frame);
    }
    let pending = null, nextMove = start + 300, warmup = true;
    let last = -1, lastTime = start, maxGap = 0;
    const tick = () => new Promise(resolve => setTimeout(resolve, 8));
    let next = tick();
    while (performance.now() - start < seconds * 1000) {
        await next;
        next = tick(); // Count readback time towards the sampling interval.
        if (document.hidden) throw Error('Keep the KVM tab visible');
        const w = source.videoWidth || source.naturalWidth || source.width;
        const h = source.videoHeight || source.naturalHeight || source.height;
        if (!w || !h) continue;
        const now = Date.now();
        ctx.drawImage(source, 0, h / 2, w, 1, 0, 0, 32, 1);
        const p = ctx.getImageData(0, 0, 32, 1).data;
        let bits = 0;
        for (let i = 0; i < 24; i++) bits |= (p[4 * (i + 4)] > 125) << i;
        if ((bits >>> 16) !== 0x5a || last === bits) continue;
        last = bits;
        const t = performance.now();
        maxGap = Math.max(maxGap, t - lastTime);
        lastTime = t;
        // Signed modular difference; clocks must already be closely synchronized.
        times.push((((now - bits + 32768) & 65535) - 32768) + offsetMs);
        if (testMouse) {
            const right = p[8] > 125;
            if ((p[4] > 125) === right) throw Error('Missing mouse echo marker');
            if (pending) {
                if (t - pending.sent > 1500) throw Error('Mouse echo timed out');
                if (right === pending.right) {
                    echoes.push(t - pending.sent);
                    pending = null;
                    nextMove = t + 100;
                }
            } else if (t >= nextMove) {
                // Use the page's normal event handling, queue and WebSocket.
                const box = document.getElementById('stream-box');
                const rect = box.getBoundingClientRect();
                // Prime a newly enumerated absolute pointer at a third
                // coordinate. A repeated position need not generate motion.
                const x = warmup ? .4 : (right ? .35 : .65);
                if (warmup) {
                    warmup = false;
                    nextMove = t + 700;
                } else {
                    pending = {sent: performance.now(), right: !right};
                }
                box.dispatchEvent(new MouseEvent('mousemove', {
                    clientX: rect.left + rect.width * x,
                    clientY: rect.top + rect.height * .35,
                }));
            }
        }
    }
    const end = performance.now();
    if (!times.length) throw Error('No test pattern decoded');
    function stats(samples) {
        samples.sort((a, b) => a - b);
        const n = samples.length;
        return {samples: n, medianMs: samples[Math.floor(n / 2)], p95Ms: samples[Math.floor(n * .95)]};
    }
    const result = {...stats(times), fps: times.length * 1000 / (end - start),
                    maxGapMs: Math.max(maxGap, end - lastTime)};
    if (submit.length) {
        result.receiveToPresentation = stats(submit);
        result.receiveToExpectedDisplay = stats(display);
    }
    if (decode.length) result.decode = stats(decode);
    if (testMouse) {
        if (!echoes.length) throw Error('No mouse echoes');
        result.mouseToVideo = stats(echoes);
    }
    return result;
})();
