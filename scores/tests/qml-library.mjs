import { readFileSync } from 'node:fs';
import { createContext, runInContext } from 'node:vm';

// Resolve the local QML JavaScript imports for the offline radio checks.
export function load(url) {
    const scope = createContext({});
    const source = readFileSync(url, 'utf8').replace(/^\.pragma library$/m, '')
        .replace(/^\.import "([^"]+)" as (\w+)$/gm, (_, path, name) => {
            scope[name] = load(new URL(path, url));
            return '';
        });
    runInContext(source, scope, {filename: url.pathname});
    return scope;
}
