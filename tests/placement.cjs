const fs = require('node:fs'), vm = require('node:vm'), assert = require('node:assert/strict');
const id = 'io.github.austinwilkerson.augustan';
const entry = {id, placement: 'left', format: 'date-seconds'};
const clock = {id: 'omarchy.clock'};
const before = {center: [entry, clock]}, after = {center: [clock, entry]};
const left = {center: [clock], left: [entry]}, right = {center: [clock], right: [entry]};
const tray = {center: [clock], tray: [entry]};
const c = vm.createContext({});
vm.runInContext(fs.readFileSync('Model.js', 'utf8'), c);
const Model = c;
assert.equal(Model.barPlacement(before, id), 'centerBegin');
assert.equal(Model.barPlacement(after, id), 'centerEnd');
assert.equal(Model.barPlacement(left, id), 'left');
assert.equal(Model.barPlacement(right, id), 'right');
assert.equal(Model.barPlacement(tray, id), 'tray');
assert.equal(Model.barPlacement({center: ['other', id, 'spacer', 'omarchy.clock']}, id), 'center');
assert.equal(Model.barPlacement({centerBegin: [id], center: [clock]}, id), 'centerBegin');
assert.equal(Model.barClockSide({centerBegin: [id], center: [clock]}, id), '');
assert.equal(Model.barPlacement({}, id), '');
assert.equal(Model.barPlacement(null, id), '');
assert.equal(Model.barClockSide(left, id), '');
assert.ok(!Model.placementChoices(after, id).includes('center'));
assert.ok(Model.placementChoices({center: ['other', clock, entry]}, id).includes('center'));
assert.equal(Model.placementCommand(after, id, 'centerEnd').join(' '), 'omarchy bar move ' + id + ' --after omarchy.clock');
assert.equal(Model.placementCommand({center: [entry]}, id, 'centerEnd').join(' '), 'omarchy bar move ' + id + ' --section centerEnd --index 0');
assert.equal(Model.placementCommand(after, id, 'wrong'), null);
assert.equal(Model.placementMatches(before, id, Model.placementCommand(after, id, 'centerEnd')), false);
assert.equal(Model.placementMatches(after, id, Model.placementCommand(before, id, 'centerEnd')), true);
assert.equal(Model.placementMatches({right:['other', entry]}, id, Model.placementCommand(after, id, 'right')), false);

// Exercise the actual QML placement functions with fake shell snapshots and
// process/timer objects. Native Process signal delivery is covered separately
// by the optional Quickshell fixture.
const qml = fs.readFileSync('Augustan.qml', 'utf8');
const funcs = qml.slice(qml.indexOf('    function place(section)'), qml.indexOf('    onLiveLayoutChanged:'));
const onExit = qml.match(/onExited: function\(exitCode\) \{([\s\S]*?)\n        \}/)[1];
const onDeadline = qml.match(/id: placementTimeout[\s\S]*?onTriggered: \{([\s\S]*?)\n        \}/)[1];
function fixture(layout, launch = true) {
    let running = false;
    const context = vm.createContext({
        Model, liveLayout: layout, moduleName: id, requestedPlacement: '', requestedCommand: null,
        failedCommand: null, placementSerial: 0, placementExited: false, placementError: '',
        placement: {get running() {return running;}, set running(v) {running = v && launch;}, command: null},
        placementTimeout: {active: false, restart() {this.active = true;}, stop() {this.active = false;}},
        placementDiagnostics: {text: ''}, strings:{t: () => 'Move not confirmed'},
        get actualPlacement() {return Model.barPlacement(this.liveLayout, id);},
        settings: entry
    });
    context.root = context;
    vm.runInContext(funcs + '\nfunction exit(exitCode) { placement.running = false; ' + onExit +
        '\n}\nfunction deadline() { ' + onDeadline + '\n}', context);
    context.observe = next => {context.liveLayout = next; context.observePlacement();};
    return context;
}
function checkIdle(f, layout, desired) {
    assert.equal(f.requestedPlacement, '');
    assert.equal(f.placementError, '');
    assert.equal(f.placementTimeout.active, false);
    assert.equal(Model.barPlacement(layout, id), desired);
    assert.deepEqual(f.settings, entry, 'Placement must never write settings');
}
let f = fixture(after);
f.place('right'); assert.equal(f.requestedPlacement, 'right');
f.exit(0); assert.equal(f.requestedPlacement, 'right', 'Wait for authoritative snapshot');
f.observe(right); checkIdle(f, right, 'right');

f = fixture(after); f.place('right'); f.observe(right); f.exit(1);
checkIdle(f, right, 'right'); // Move applied, IPC acknowledgment lost.

f = fixture(after); f.place('right'); f.exit(1);
assert.equal(f.placementError, 'Move not confirmed'); assert.equal(f.requestedPlacement, '');
f.observe(right); checkIdle(f, right, 'right'); // Late shell update clears error.

f = fixture(after); f.place('left'); f.observe(left); f.deadline();
assert.equal(f.placement.running, false); checkIdle(f, left, 'left');

f = fixture(after); f.place('left'); f.deadline();
assert.equal(f.placementError, 'Move not confirmed'); assert.equal(f.placement.running, false);
assert.equal(f.requestedPlacement, '');
f.observe(left); checkIdle(f, left, 'left'); // Even later success after deadline.
f.place('right'); f.observe(right); f.exit(0); checkIdle(f, right, 'right');

f = fixture(after, false); f.place('left');
assert.equal(f.requestedPlacement, ''); assert.equal(f.placementError, 'Move not confirmed');
assert.equal(f.placementTimeout.active, false); // Failed launch unlocks.
f = fixture(after); f.place('centerEnd'); assert.equal(f.placement.running, false);
f.observe(tray); checkIdle(f, tray, 'tray'); // External move / recreated widget.
assert.equal(Model.barPlacement(f.liveLayout, id), 'tray');
console.log('Authoritative placement, lost acknowledgments, timeout, late updates, retry and external moves passed.');
