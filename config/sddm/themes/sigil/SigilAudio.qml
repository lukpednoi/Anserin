import QtQuick

// Safe lazy WAV audio player for Sigil SDDM.
// Instantiates QtMultimedia.SoundEffect lazily on first interaction inside try/catch,
// and disables cleanly if the boot environment has no audio output device (zero boot lag or spam).
Item {
    id: audioRoot
    property bool soundEnabled: true
    property bool _disabled: false
    property var _effects: ({})

    readonly property var _files: ({
        key_0: ["key_0.wav", 0.72], key_1: ["key_1.wav", 0.72],
        key_2: ["key_2.wav", 0.72], key_3: ["key_3.wav", 0.72],
        key_4: ["key_4.wav", 0.72], key_5: ["key_5.wav", 0.72],
        key_6: ["key_6.wav", 0.72], key_7: ["key_7.wav", 0.72],
        key_8: ["key_8.wav", 0.72], key_9: ["key_9.wav", 0.72],
        backspace: ["backspace.wav", 0.65],
        hover: ["hover.wav", 0.30],
        cycle: ["cycle.wav", 0.62],
        toggle_on: ["toggle_on.wav", 0.68],
        toggle_off: ["toggle_off.wav", 0.62],
        reveal_on: ["reveal_on.wav", 0.58],
        reveal_off: ["reveal_off.wav", 0.55],
        fail: ["fail.wav", 0.78],
        unlock: ["unlock.wav", 0.80],
        power: ["power.wav", 0.62]
    })

    function _play(name) {
        if (!soundEnabled || _disabled) return;
        const spec = _files[name];
        if (!spec) return;
        let fx = _effects[name];
        if (!fx) {
            try {
                const src = Qt.resolvedUrl("sounds/" + spec[0]);
                const qml = 'import QtMultimedia; SoundEffect { source: "' + src + '"; volume: ' + spec[1] + ' }';
                fx = Qt.createQmlObject(qml, audioRoot, "sigil_sfx_" + name);
                if (!fx) { _disabled = true; return; }
                _effects[name] = fx;
            } catch (e) {
                _disabled = true;
                return;
            }
        }
        try {
            // SoundEffect.Error === 3
            if (fx.status === 3) { _disabled = true; return; }
            if (fx.playing) fx.stop();
            fx.play();
        } catch (e) {
            _disabled = true;
        }
    }

    function playKey(len) { _play("key_" + (Math.max(0, len - 1) % 10)); }
    function playBackspace() { _play("backspace"); }
    function playHover() { _play("hover"); }
    function playCycle() { _play("cycle"); }
    function playToggle(on) { _play(on ? "toggle_on" : "toggle_off"); }
    function playReveal(on) { _play(on ? "reveal_on" : "reveal_off"); }
    function playFail() { _play("fail"); }
    function playUnlock() { _play("unlock"); }
    function playPower() { _play("power"); }
}
