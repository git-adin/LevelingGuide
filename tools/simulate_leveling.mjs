import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const [foreverDB] = process.argv.slice(2);
if (!foreverDB) {
    console.error('Usage: node tools/simulate_leveling.mjs "<ForeverDB addon folder>"');
    process.exit(2);
}

const checkout = name => readFileSync(new URL(`../LevelingGuide/${name}.lua`, import.meta.url), 'utf8');
const provider = name => readFileSync(`${foreverDB}/Data/${name}.lua`, 'utf8');
const travelData = provider('Travel');
const xpData = provider('QuestXP');
const mapData = checkout('RouteMaps');
const questData = checkout('QuestActionsData');
const snapshotId = source => createHash('sha256').update(source).digest('hex').slice(0, 12);

// Classic-era proxy for the 59 XP bars, not a claim about the Forever server curve.
const xpBars = [400,900,1400,2100,2800,3600,4500,5400,6500,7600,8800,10100,11400,12900,14400,
    16000,17700,19400,21300,23200,25200,27300,29400,31700,34000,36400,38900,41400,44300,47400,
    50800,54500,58600,62800,67100,71600,76100,80800,85700,90700,95800,101000,106300,111800,
    117500,123200,129100,135100,141200,147500,153900,160400,167100,173900,180800,187900,195000,
    202300,209800];
const xpForQuest = new Map([...xpData.match(/^q=\{([^\n]+)\},/m)[1].matchAll(/\[(\d+)\]=(\d+)/g)]
    .map(([, id, xp]) => [+id, +xp]));
const xpCurve = xpData.match(/^curve=\{([^}]+)\}/m)[1].split(',').map(Number);

const mapPattern = /ns\.routeMaps\[(\d+)\] = \{ c = (\d+), t = ([^,]+), l = ([^,]+), h = ([^,]+), w = ([^ }]+) /g;
const maps = new Map([...mapData.matchAll(mapPattern)]
    .map(([, id, continent, top, left, height, width]) => [+id, [+continent, +top, +left, +height, +width]]));
function toWorld(map, x, y) {
    const transform = maps.get(map);
    if (!transform) return undefined;
    const [continent, top, left, height, width] = transform;
    return [continent, top - y * height, left - x * width];
}
const questCoordinates = new Map([...questData.matchAll(/^\s*\[(\d+)\]=\{([^\n]+)\},$/gm)]
    .map(([, id, row]) => [+id, {
        points: ['start', 'objective', 'finish'].map(field => {
            const point = row.match(new RegExp(`(?:^|, )${field}=\\{(\\d+),([\\d.]+),([\\d.]+)\\}`));
            return point && toWorld(+point[1], +point[2], +point[3]);
        }),
        minimum: +(row.match(/(?:^|, )minimum=(\d+)/)?.[1] ?? 1),
        prev: +(row.match(/(?:^|, )prev=(\d+)/)?.[1] ?? 0),
    }]));

function getRows(name) {
    const source = checkout(name);
    const starts = [...source.matchAll(/\bid = "([a-z0-9_]+)", level = (\d+)/g)];
    return starts.map(([match, id, level], index) => {
        const offset = starts[index].index + match.length;
        const row = source.slice(offset, starts[index + 1]?.index);
        return { id, level: +level, dungeon: row.includes('dungeon = true'),
            quests: [...row.matchAll(/\{\s*id\s*=\s*(\d+)\s*,\s*title\s*=/g)].map(([, quest]) => +quest) };
    });
}

function routeFor(side) {
    const base = side === 'h' ? getRows('Route') : [
        ...getRows('Starts').filter(row => ['northshire', 'goldshire'].includes(row.id)),
        ...getRows('Alliance').filter((row, i, rows) => i <= 2 || i >= rows.findIndex(item => item.id === 'wetlands_18_22')),
    ];
    const faction = side === 'h' ? 'horde' : 'alliance';
    const preference = getRows('ForeverZones').filter(row => row.id.startsWith(`river_${faction}_`)
        || row.id.startsWith(`hyjal_${faction}_`));
    const river = preference.find(row => row.id.startsWith('river_')).level;
    const hyjal = preference.find(row => row.id.startsWith('hyjal_')).level;
    const route = [];
    for (const row of base) {
        while (preference[0]?.level <= row.level) route.push(preference.shift());
        if (row.dungeon || (row.level < hyjal && (row.level < river || row.level >= 45))) route.push(row);
    }
    return route.concat(preference).filter(row => !row.dungeon && row.level < 60);
}

const travelField = key => travelData.match(new RegExp(`^  ${key} = "([^"]+)"`, 'm'))[1];
const alphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_';
const hubs = travelField('hubs').split(';').map(row => {
    const [ref, continent, x, y, side] = row.split('~');
    return { ref, point: [+continent, +x, +y], side };
});
const indices = new Map(hubs.map((hub, index) => [hub.ref, index]));
const matrix = travelField('walk');
const walkEdges = [];
for (let start = 0; start < matrix.length; start += 8) {
    const row = [...matrix.slice(start, start + 8)].map(letter => alphabet.indexOf(letter));
    walkEdges.push({ from: row[0] * 64 + row[1], to: row[2] * 64 + row[3],
        yards: (row[4] * 64 + row[5]) * 2, a: row[6], h: row[7] });
}
const measured = new Map(travelField('measured').split(' ').map(row => {
    const [from, to, seconds] = row.split('>').map(Number);
    return [`${from}>${to}`, seconds];
}));
const flights = travelField('flights').split(' ').map(row => {
    const [from, to, yards] = row.split('>').map(Number);
    return { from: indices.get(`f${from}`), to: indices.get(`f${to}`),
        seconds: 10 + (measured.get(`${from}>${to}`) ?? yards / 32) };
}).filter(edge => edge.from !== undefined && edge.to !== undefined);
const links = [...mapData.matchAll(/\{ id = "([^"]+)", kind = "([^"]+)".*?side = "([^"]*)", both = (\w+),\s+.*?wait = (\d+), ride = (\d+)/g)]
    .map(([, id, kind, side, both, wait, ride]) => ({
        from: indices.get(`l${id}:a`), to: indices.get(`l${id}:b`), kind,
        side: side.toLowerCase() || 'n', both: both === 'true', wait: +wait, ride: +ride,
    })).filter(edge => edge.from !== undefined && edge.to !== undefined);
const components = new Map([...travelData.matchAll(/\[(\d+)\] = \{ x0 = (-?\d+), y0 = (-?\d+), cell = (\d+), cols = (\d+), rows = (\d+), s = "([^"]+)"/g)]
    .map(([, continent, x0, y0, cell, cols, rows, grid]) => [+continent, [+x0, +y0, +cell, +cols, +rows, grid]]));
function land([continent, x, y]) {
    const [x0, y0, cell, cols, rows, grid] = components.get(continent) ?? [];
    const col = Math.floor((x - x0) / cell);
    const row = Math.floor((y - y0) / cell);
    return col >= 0 && col < cols && row >= 0 && row < rows ? grid[col * rows + row] : '0';
}
function distance(a, b) {
    return a[0] === b[0] ? Math.hypot(a[1] - b[1], a[2] - b[2]) : Infinity;
}
const minutes = (seconds) => Math.round(seconds / 60);
const hours = seconds => +(seconds / 3600).toFixed(2);
const allowed = (hubSide, side) => hubSide === side || hubSide === 'n';

function transport(from, to, side, level, known, scenario) {
    const start = hubs.length;
    const finish = start + 1;
    const graph = Array.from({ length: finish + 1 }, () => []);
    const speed = level < 40 ? 7 : scenario.mountedSpeed;
    const add = (a, b, seconds, kind) => graph[a].push({ to: b, seconds, kind });
    const connectWalk = (a, b, yards) => {
        add(a, b, yards / speed, 'walk');
        add(b, a, yards / speed, 'walk');
    };
    for (const edge of walkEdges) {
        if (edge[side] < 63) connectWalk(edge.from, edge.to, edge.yards);
    }
    for (const edge of links) {
        if (!allowed(edge.side, side)) continue;
        const seconds = edge.wait * scenario.wait + edge.ride;
        add(edge.from, edge.to, seconds, edge.kind);
        if (edge.both) add(edge.to, edge.from, seconds, edge.kind);
    }
    for (const edge of flights) {
        if (known.has(edge.from) && known.has(edge.to)) add(edge.from, edge.to, edge.seconds, 'flight');
    }
    for (const [index, point] of [[start, from], [finish, to]]) {
        const candidates = hubs.map(({ point: target, side: hubSide }, hub) => ({
            hub, distance: distance(point, target), compatible: land(point) === land(target) && land(point) !== '0',
            allowed: allowed(hubSide, side),
        })).filter(candidate => candidate.allowed && candidate.distance <= (candidate.compatible ? 4000 : 500))
            .sort((a, b) => a.distance - b.distance).slice(0, 8);
        for (const candidate of candidates) connectWalk(index, candidate.hub, candidate.distance * 1.3);
    }
    const direct = distance(from, to);
    if (direct < 500 || (land(from) !== '0' && land(from) === land(to) && direct <= 6000)) {
        connectWalk(start, finish, direct * 1.3);
    }
    const settled = new Set();
    const cost = Array(finish + 1).fill(Infinity);
    const parent = [];
    cost[start] = 0;
    for (;;) {
        let current;
        for (let node = 0; node <= finish; node++) {
            if (!settled.has(node) && cost[node] < (cost[current] ?? Infinity)) current = node;
        }
        if (current === undefined) return { seconds: 25 * 60, modes: ['unmapped transfer'] };
        if (current === finish) break;
        settled.add(current);
        for (const edge of graph[current]) {
            const seconds = cost[current] + edge.seconds;
            if (seconds < cost[edge.to]) {
                cost[edge.to] = seconds;
                parent[edge.to] = { previous: current, kind: edge.kind };
            }
        }
    }
    const modes = [];
    for (let node = finish; node !== start; node = parent[node].previous) modes.unshift(parent[node].kind);
    return { seconds: cost[finish], modes };
}

// Solve the same precedence-constrained, three-quest batch and same start/end hub each time.
function batchCost(hub, quests, policy) {
    const walk = (a, b) => distance(a, b) * 1.3;
    const indices = new Map(quests.map((quest, index) => [quest.id, index]));
    function search(cursor, next) {
        const candidates = quests.map(({ points, prev }, i) => ({ point: points[next[i]], i, previous: indices.get(prev) }))
            .filter(({ point, previous }) => point && (previous === undefined || next[previous] === quests[previous].points.length));
        if (!candidates.length) {
            if (quests.some((quest, index) => next[index] !== quest.points.length)) {
                throw new Error('Quest dependencies left an incomplete batch');
            }
            return walk(cursor, hub);
        }
        const ordered = candidates.sort((a, b) => walk(cursor, a.point) - walk(cursor, b.point) || a.i - b.i);
        const choices = policy === 'optimal' ? ordered : [policy === 'greedy' ? ordered[0] : candidates
            .reduce((first, candidate) => first.i < candidate.i ? first : candidate)];
        return Math.min(...choices.map(({ point, i }) => {
            const following = [...next];
            following[i]++;
            return walk(cursor, point) + search(point, following);
        }));
    }
    return search(hub, quests.map(() => 0));
}

function bandsFor(side) {
    const route = routeFor(side).sort((a, b) => a.level - b.level);
    if (route[0].level !== 1 || route.at(-1).level !== 59) throw new Error('Incomplete level coverage');
    const seen = new Set();
    return route.map((row, index) => {
        const end = route[index + 1]?.level ?? 60;
        const first = row.quests.map(id => questCoordinates.get(id)?.points.filter(Boolean) ?? [])
            .find(points => points.length);
        if (!first) throw new Error(`No coordinates for ${row.id}`);
        const hub = first[0];
        const tasks = [];
        const remainingXP = xpBars.slice(row.level - 1, end - 1).reduce((total, xp) => total + xp, 0);
        let sampledXP = 0;
        for (const id of row.quests) {
            const data = questCoordinates.get(id);
            if (seen.has(id) || !data || data.minimum >= end || (data.prev && !seen.has(data.prev))) continue;
            const points = data.points.filter(Boolean);
            if (!data.points[0] || !data.points[2] || points.some(point => distance(hub, point) > 2800)) continue;
            const xp = xpForQuest.get(id) ?? xpCurve[row.level - 1];
            if (sampledXP + xp > remainingXP) continue;
            tasks.push({ id, prev: data.prev, points });
            seen.add(id);
            sampledXP += xp;
        }
        return { id: row.id, level: row.level, end, remainingXP, hub, tasks, sampledXP };
    });
}

function simulate(side, bands, scenario, policy, useFlights) {
    let travel = 0, local = 0, work = 0, questXP = 0, questCount = 0;
    const modeCounts = {};
    const checkpoints = [];
    const unmappedTransfers = [];
    const known = new Set();
    for (let i = 0; i < bands.length; i++) {
        const band = bands[i];
        if (i > 0) {
            const leg = transport(bands[i - 1].hub, band.hub, side, band.level, known, scenario);
            travel += leg.seconds;
            for (const mode of new Set(leg.modes)) modeCounts[mode] = (modeCounts[mode] ?? 0) + 1;
            if (leg.modes.includes('unmapped transfer')) unmappedTransfers.push([bands[i - 1].id, band.id]);
        }
        const speed = band.level < 40 ? 7 : scenario.mountedSpeed;
        for (let j = 0; j < band.tasks.length; j += 3) {
            local += batchCost(band.hub, band.tasks.slice(j, j + 3), policy) / speed;
        }
        let unmodeled = band.remainingXP - band.sampledXP;
        for (let level = band.level; level < band.end; level++) {
            const rate = (3500 + 825 * level) * scenario.workRate;
            const residual = Math.min(unmodeled, xpBars[level - 1]);
            work += residual / rate * 3600;
            unmodeled -= residual;
        }
        work += band.sampledXP * 3600 / ((6500 + 1050 * band.level) * scenario.workRate);
        questXP += band.sampledXP;
        questCount += band.tasks.length;
        if (useFlights) {
            const points = [band.hub, ...band.tasks.flatMap(task => task.points)];
            for (const [index, hub] of hubs.entries()) {
                if (hub.ref.startsWith('f') && allowed(hub.side, side) && points.some(point => distance(point, hub.point) <= 750)) {
                    known.add(index);
                }
            }
        }
        checkpoints.push({ level: band.end, route: band.id, elapsedHours: hours(travel + local + work) });
    }
    return { policy, flights: useFlights, totalHours: hours(travel + local + work), transferMinutes: minutes(travel),
        localMinutes: minutes(local), workHours: hours(work), questXP, questCount, modeCounts, unmappedTransfers, checkpoints };
}

const scenarios = [
    { name: 'favorable', workRate: 1.25, wait: 0.5, mountedSpeed: 11.2 },
    { name: 'central', workRate: 1, wait: 1, mountedSpeed: 11.2 },
    { name: 'conservative', workRate: 0.75, wait: 1.5, mountedSpeed: 7 },
];
const runs = ['h', 'a'].map(side => {
    const bands = bandsFor(side);
    if (bands.reduce((sum, band) => sum + band.remainingXP, 0) !== xpBars.reduce((a, b) => a + b, 0)) {
        throw new Error('A level band was skipped or counted twice');
    }
    const results = scenarios.map(scenario => {
        const runs = [simulate(side, bands, scenario, 'authored', false), simulate(side, bands, scenario, 'authored', true),
            simulate(side, bands, scenario, 'greedy', true), simulate(side, bands, scenario, 'optimal', true)];
        if (runs[3].localMinutes > Math.min(runs[1].localMinutes, runs[2].localMinutes)) {
            throw new Error('Exhaustive batch solver must include both heuristic orders');
        }
        return { scenario: scenario.name, runs };
    });
    return { route: side === 'h' ? 'Horde Skyborne' : 'Alliance Human', bands: bands.length, results };
});
console.log(JSON.stringify({ input: { travel: snapshotId(travelData), xp: snapshotId(xpData), maps: snapshotId(mapData),
    quests: snapshotId(questData), route: snapshotId(['Route', 'Starts', 'Alliance', 'ForeverZones', 'Routes'].map(checkout).join('\n')),
    taxiEdges: flights.length, scheduledLinks: links.length, walkEdges: walkEdges.length,
    modeledXpTo60: xpBars.reduce((a, b) => a + b, 0) }, runs }, null, 2));
