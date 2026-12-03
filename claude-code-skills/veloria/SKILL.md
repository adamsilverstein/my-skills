---
name: veloria
description: "Use when a question is about code across the WordPress.org plugin or theme directory, or across WordPress core releases, rather than one local checkout: 'does anything in the plugin directory call X()', 'which popular plugins use the Y filter', 'how many themes still use Z', 'who would break if we change or deprecate this function, hook, class, block or option', 'find plugins that do X', 'which core version added this', checking real-world usage before a core or Gutenberg change, a dev note or a Trac ticket. Also when asked to search Veloria, veloria.dev or WPDirectory."
---

# Veloria

[Veloria](https://veloria.dev/) is a regex code search over the latest release of every plugin (80,000+) and theme (15,000+) on WordPress.org, and every tagged WordPress core release. It is the successor to wpdirectory.net. Results come back ranked by active installs, so it answers "who uses this, and how much does it matter" in one or two queries.

**The search finds text. The question is almost always about use.** A bare name matches comments, docblocks, changelogs, PHPCS allowlists, translated strings and bundled copies of core files. Search for the syntax of the use, then read the lines before reporting.

## The wrapper

```sh
python3 ~/.claude/skills/veloria/scripts/veloria.py <command> [args...]
```

It calls Veloria's public MCP endpoint (`https://veloria.dev/mcp`, no key, no login) and needs only Python 3. Pass the regex in single quotes; no JSON escaping. If the `mcp__veloria__*` tools are connected, they are the same tools with the same parameters, and everything below applies to them too.

| Command | What it does |
|---|---|
| `search '<regex>'` | Search every extension. Prints totals and the 50 most-installed extensions with a match |
| `search … -m 40 -C 2` | Also print the first 40 matching lines with 2 lines of context (0 to 5) |
| `search … --slugs` | List every slug with a match, past the top 50 |
| `grep <slug> '<regex>'` | Search inside one extension |
| `read <slug> <path> --start 200 --lines 60` | Print part of a file |
| `files <slug> --pattern '*.php'` | List an extension's files |
| `info <slug>` | Version, active installs, requires and tested-up-to |
| `find <text>` | Look up slugs by name |

Options for `search`: `--repo plugins|themes|cores` (default `plugins`; a core "slug" is a version such as `6.7.1`), `--files '<regex>'` and `--exclude '<regex>'` on the file path, `-s` for case-sensitive. The default is case-insensitive, which is right for PHP function names; use `-s` for JavaScript identifiers and for hook names.

## Workflow

1. **Turn the question into the syntax of the use.** Pick the pattern from the table below. Do not start with the bare name.
2. **Search, and read the two header lines.** `N matches across M plugins`, then the ranked list. If the wrapper prints `WARNING: truncated`, the list is wrong: narrow the pattern and run it again.
3. **Read matching lines** with `-m` and `-C 2`. Sort them into real uses, definitions, bundled copies and mentions. When one line does not settle it, `read` the file around it.
4. **Run the complement search** when the first pattern could miss a form of the use (see "What a pattern misses").
5. **Report** what the answer covers and what it does not (see "Reporting").

## Patterns for real use

Veloria uses Go RE2: no lookahead, no lookbehind, no backreferences. Matching is per line. Replace the placeholder names; the rest is ready to paste inside single quotes (write `'\''` or use double quotes where the pattern itself has a single quote).

```text
# Who hooks a filter or action
add_(filter|action)\(\s*['"]hook_name['"]

# Who fires a hook
(apply_filters|do_action)(_ref_array|_deprecated)?\(\s*['"]hook_name['"]

# Who unhooks a core callback
remove_(filter|action)\(\s*['"]hook_name['"],\s*['"]callback_name['"]

# Who calls a PHP function. Then search the definition and subtract it
\bfunction_name\s*\(
function\s+function_name\s*\(

# Who calls a PHP method
(->|::)method_name\s*\(

# Who calls a JS method (-s)
\.methodName\s*\(

# Who defines or overrides something
function\s+name\s*\(|name\s*[:=]\s*function
class\s+\w+\s+extends\s+\\?Core_Class\b

# Who uses a class
new\s+\\?Class_Name\b|\bClass_Name::|extends\s+\\?Class_Name\b

# Who uses a JS package export (-s)
import\s.*\buseEntityRecord\b.*@wordpress/core-data|wp\.coreData\.useEntityRecord

# Who reads or writes an option or meta key
(get|update|add|delete)_option\(\s*['"]key_name['"]
(get|update|add|delete)_(post|user|term|comment)_meta\([^,]*,\s*['"]key_name['"]

# Who registers a block variation of a core block, or declares a block (--files 'block\.json$')
registerBlockVariation\(\s*['"]core/
"name":\s*"vendor/block"

# Who relies on a block's markup (--files '\.(css|scss|js)$')
\.wp-block-gallery\b

# Who uses a REST route
/wp/v2/media\b
```

For a deprecation, run the call pattern against `--repo themes` as well.

Two worked examples:

```sh
V="python3 $HOME/.claude/skills/veloria/scripts/veloria.py"

# "Which popular plugins use the image_editor_output_format filter?"
# Hookers only, PHP only. The bare name returns 226 matches in 93 plugins; this returns 72 in 50.
$V search "add_filter\(\s*['\"]image_editor_output_format['\"]" --files '\.php$' -s -m 40 -C 1

# "Does anything in the plugin directory call prepareSrc() directly?"
# Call sites only: a leading . > or : keeps out `prepareSrc: function`.
$V search '[.>:]prepareSrc\s*\(' -s --exclude '\.min\.js$' -m 60
```

## Telling real use from noise

| What the line looks like | What it is |
|---|---|
| Starts with `*`, `//`, `#`, or sits in a `.md`, `.txt`, `.pot` or changelog file | A mention. Not a use |
| The name inside a string list beside `// phpcs:ignore`, or in a sniff or stub file | An allowlist. Not a use |
| `function name(` or `name: function` | A definition of a same-named thing, or a bundled copy. Not a call |
| The identical line at a similar path in many unrelated plugins | A bundled copy of a library or of a core file. Group it as one entry and say how many plugins ship it |
| The hook name inside `apply_filters(` in a plugin | The plugin re-fires or mirrors core's hook. Different from hooking it |
| `remove_all_filters( 'hook_name' )` or `remove_filter(` | The plugin strips callbacks, its own or everyone's. Not a hooker, but affected by a change. Report it separately |
| The name is part of a longer one (`wp_get_image_editor_output_format`, `_prepareSrc`, `prepareSrcValues`) | A different symbol. Add `\b` or the quotes around the name |
| A list of core function names in a `scoper.inc.php`, `php-scoper` or stubs file | A build tool's exclude list. Not a use |
| Guarded by `function_exists(` or `method_exists(` or a version check | A real use that will not fatal on removal, though the feature may quietly stop working. Read the fallback and report it separately |
| Under `vendor/`, `node_modules/`, `tests/`, `build/` or in `*.min.js` | Third-party or generated. Exclude unless the question is about shipped code |

To see bundled copies at a glance, group the matching lines:

```sh
$V search '[.>:]prepareSrc\s*\(' -s -m 100 | grep '^  >' | sort | uniq -c | sort -rn
```

A count of 28 for one identical line means 28 copies of one file, not 28 independent integrations.

A noise filter to start from, and loosen if the question is about shipped bundles:

```sh
--exclude '(vendor|node_modules|tests?|languages)/|\.min\.(js|css)$|\.map$'
```

File filters match anywhere in the path. Do not anchor them with `^`.

## What a pattern misses

Run a second search when any of these could apply, and say in the report which ones were not checked.

| Blind spot | Complement |
|---|---|
| The call spans lines: hook name on its own line, or held in an array of hooks | Search the quoted name alone, `['"]hook_name['"]`, and subtract the plugins already found |
| The hook or function name is built at run time (`"save_post_{$type}"`, `$prefix . '_format'`) | Search the static part: `save_post_` |
| A callback is passed by name, never called with `(` | `['"]function_name['"]` |
| PHP namespaces and aliases (`use function`, `use Foo\Bar as Baz`) | Search the `use` line, then `grep` those plugins |
| JS that was minified or bundled: the name is renamed or the line is cut at 250 characters | Search the unminified source without `--exclude`, and say that built files hide usage |
| Themes | Repeat with `--repo themes`. Themes are not in the plugin search |

## Reading the numbers

- **Ranking is by active installs**, as WordPress.org reports them: bucketed (`5,000,000` means 5 million or more), and a line with no install count means fewer than 10. "Popular" has no fixed meaning, so state the threshold used (for example 10,000 or more).
- **At most 100 matches are kept per extension.** A count of exactly 100 means "100 or more".
- **A search stops at 100,000 matches.** Slugs are scanned alphabetically, so a truncated search covers only the start of the alphabet and its "most installed" list is wrong. The wrapper prints `WARNING: truncated`. A result full of slugs beginning with `a` is the same signal.
- **The summary lists 50 extensions.** `--slugs` lists the rest, without install counts; `info <slug>` gives the count for one.
- **Zero matches is an answer only for the pattern searched.** Before reporting "nothing uses it", confirm the pattern finds a known use (search `--repo cores`, or a plugin known to use it), then check the blind spots above.
- **One release of each extension is indexed, and it can trail the live directory by a few releases.** The version in the summary line is the version that was searched. When a top result decides the answer, compare it with the live release: `https://api.wordpress.org/plugins/info/1.2/?action=plugin_information&request[slug]=<slug>` gives the current version and installs, and `https://plugins.svn.wordpress.org/<slug>/tags/<version>/<path>` the current file.
- **Only what is hosted on WordPress.org is covered.** Premium plugins, GitHub-only plugins and site-specific code are not.

Limits: regex at most 255 bytes, a search times out at 60 seconds, about 100 requests a minute. A pattern needs a literal run of three or more characters to be fast; `a.b` scans everything and truncates. An identical search is cached, so repeating one is free.

## Reporting

An answer states, in this order:

1. **The finding**, in one sentence: how many extensions really use it (each plugin shipping a bundled copy counts), and whether any are widely installed.
2. **The uses that matter**, most-installed first: name, slug, active installs, `path:line`, and the line itself. Group bundled copies as one entry, with the number of plugins that ship it.
3. **What was excluded** and why: mentions, definitions, vendored copies, with counts.
4. **The exact patterns searched**, so the user can rerun them at https://veloria.dev/.
5. **What it does not cover**: unchecked blind spots, truncation, index lag, and code that is not on WordPress.org.

Link an extension as `https://wordpress.org/plugins/<slug>/` (or `/themes/<slug>/`). Link a line with the version from the search summary, since `trunk` is not always kept up to date and some plugins leave it empty:

- Plugin: `https://plugins.trac.wordpress.org/browser/<slug>/tags/<version>/<path>#L<line>`
- Theme: `https://themes.trac.wordpress.org/browser/<slug>/<version>/<path>#L<line>`
- Core: `https://core.trac.wordpress.org/browser/tags/<version>/src/<path>#L<line>`. Core results show the built release, so add `src/` to the path; files built from JavaScript sources have no line-for-line match there.

## Common mistakes

| Mistake | Fix |
|---|---|
| Reporting the count from a bare-name search as "plugins using X" | Search the use syntax, read the lines, count the real uses |
| Listing the top results of a truncated search as the most popular users | Narrow the pattern until the warning goes away |
| Writing lookahead (`foo(?!bar)`) to exclude definitions | RE2 refuses it. Run the definition search separately and subtract, or anchor on the preceding character (`[.>:]name\(`) |
| Expecting `\s*` to cross a line break | Matching is per line. Use the quoted-name complement search |
| Adding `-C` when paging an earlier search | Context is fixed by the first search. Set `-C` on the search itself |
| Answering from memory or a web search instead | Neither sees the directory's source. Run the search |
