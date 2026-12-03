#!/usr/bin/env python3
"""Query Veloria (https://veloria.dev), a regex code search over every plugin,
theme and core release on WordPress.org, through its public MCP endpoint.

Standard library only. Regexes are passed as plain arguments, so they need
shell quoting (single quotes) but no JSON escaping.
"""

import argparse
import json
import re
import sys
import time
import urllib.error
import urllib.request

ENDPOINT = "https://veloria.dev/mcp"
PAGE = 100  # Largest page the server returns.
GLOBAL_MATCH_CAP = 100_000  # The server stops scanning once it has this many.
MATCH_HEADER = re.compile(r"^— .* \(([^()\s]+)\) (.+):(\d+)$")


def call(tool, arguments, retries=3):
    """Call one MCP tool and return its text. Exits with a message on failure."""
    body = json.dumps(
        {
            "jsonrpc": "2.0",
            "id": 1,
            "method": "tools/call",
            "params": {"name": tool, "arguments": arguments},
        }
    ).encode()
    request = urllib.request.Request(
        ENDPOINT,
        data=body,
        headers={
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
            "User-Agent": "veloria-skill/1.0",
        },
    )
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(request, timeout=90) as response:
                raw = response.read().decode("utf-8")
                content_type = response.headers.get("Content-Type", "")
        except urllib.error.HTTPError as error:
            if error.code == 429 and attempt < retries - 1:
                reset = error.headers.get("x-ratelimit-reset")
                wait = max(1, min(60, int(reset) - int(time.time()))) if reset else 20
                print(f"veloria: rate limited, waiting {wait}s", file=sys.stderr)
                time.sleep(wait)
                continue
            sys.exit(f"veloria: HTTP {error.code} from {ENDPOINT}")
        except (urllib.error.URLError, TimeoutError) as error:
            sys.exit(f"veloria: could not reach {ENDPOINT}: {error}")

        try:
            payload = parse_payload(raw, content_type)
        except ValueError:
            sys.exit(f"veloria: unreadable response from {ENDPOINT}")

        if "error" in payload:
            sys.exit(f"veloria: {payload['error'].get('message', payload['error'])}")
        result = payload["result"]
        text = "\n".join(c.get("text", "") for c in result.get("content", []))
        if result.get("isError"):
            # A full search queue clears in seconds; anything else is the caller's to fix.
            if "try again" in text and attempt < retries - 1:
                time.sleep(5)
                continue
            sys.exit(f"veloria: {text}")
        return text
    sys.exit("veloria: gave up after retries")


def parse_payload(raw, content_type):
    """Decode a JSON-RPC reply sent as plain JSON or as a server-sent event stream."""
    if "text/event-stream" not in content_type:
        return json.loads(raw)
    for event in raw.split("\n\n"):
        data = "\n".join(
            line[5:].lstrip() for line in event.splitlines() if line.startswith("data:")
        )
        if data:
            message = json.loads(data)
            if "result" in message or "error" in message:
                return message
    raise ValueError("no JSON-RPC reply in event stream")


def positive_int(value):
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("must be 1 or more")
    return number


def search_arguments(args):
    arguments = {
        "query": args.regex,
        "repo": args.repo,
        "case_sensitive": args.case,
        "context_lines": args.context,
    }
    if args.files:
        arguments["file_match"] = args.files
    if args.exclude:
        arguments["exclude_file_match"] = args.exclude
    return arguments


def fetch_matches(arguments, search_id, count, offset=0):
    """Yield pages of match text until `count` matches or the results run out."""
    fetched = 0
    while fetched < count:
        limit = min(PAGE, count - fetched)
        text = call(
            "search_code",
            dict(arguments, search_id=search_id, offset=offset + fetched, limit=limit),
        )
        yield text
        if "More results available" not in text:
            return
        fetched += limit


def cmd_search(args):
    arguments = search_arguments(args)
    summary = call("search_code", arguments)
    print(summary)

    total = re.search(r"^(\d+) matches across (\d+) ", summary, re.M)
    if total and int(total.group(1)) >= GLOBAL_MATCH_CAP:
        print(
            "\nWARNING: truncated. The server scans slugs alphabetically and stopped at "
            f"{GLOBAL_MATCH_CAP:,} matches, so later slugs were never searched and the "
            "install-count ranking is wrong. Narrow the regex or add --files.",
        )

    found = re.search(r"^search_id: (\S+)", summary, re.M)
    if not found or not (args.matches or args.slugs):
        return
    search_id = found.group(1)

    if args.slugs:
        # The summary names only the 50 most-installed extensions; count the rest here.
        if args.max is not None:
            limit = args.max
        else:
            limit = int(total.group(1)) if total else float("inf")
        counts = {}
        for text in fetch_matches(arguments, search_id, limit):
            for line in text.splitlines():
                header = MATCH_HEADER.match(line)
                if header:
                    counts[header.group(1)] = counts.get(header.group(1), 0) + 1
        scope = "all matches" if args.max is None else f"the first {args.max} matches"
        print(f"\nSlugs in {scope}, most-installed first:")
        for slug, count in counts.items():
            print(f"  {slug}\t{count}")
        return

    for text in fetch_matches(arguments, search_id, args.matches, args.offset):
        print("\n" + text)


def cmd_grep(args):
    arguments = {
        "repo": args.repo,
        "slug": args.slug,
        "query": args.regex,
        "case_sensitive": args.case,
        "context_lines": args.context,
    }
    if args.files:
        arguments["file_match"] = args.files
    print(call("grep_file", arguments))


def cmd_info(args):
    print(call("get_extension_details", {"repo": args.repo, "slug": args.slug}))


def cmd_files(args):
    arguments = {"repo": args.repo, "slug": args.slug}
    if args.pattern:
        arguments["pattern"] = args.pattern
    print(call("list_files", arguments))


def cmd_read(args):
    print(
        call(
            "read_file",
            {
                "repo": args.repo,
                "slug": args.slug,
                "path": args.path,
                "start_line": args.start,
                "max_lines": args.lines,
            },
        )
    )


def cmd_find(args):
    print(
        call(
            "list_extensions",
            {"repo": args.repo, "search": args.text, "limit": args.limit},
        )
    )


def cmd_stats(args):
    print(call("get_repo_stats", {}))


def main():
    repo = argparse.ArgumentParser(add_help=False)
    repo.add_argument(
        "--repo",
        choices=["plugins", "themes", "cores"],
        default="plugins",
        help="what to search (default: plugins). For cores the slug is a version, e.g. 6.7.1",
    )
    regex = argparse.ArgumentParser(add_help=False)
    regex.add_argument("-s", "--case", action="store_true", help="case-sensitive match")
    regex.add_argument(
        "-C", "--context", type=int, default=0, metavar="N", help="context lines, 0-5"
    )

    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)

    search = commands.add_parser(
        "search", parents=[repo, regex], help="regex search across every extension"
    )
    search.add_argument("regex", help="RE2 regex, at most 255 bytes")
    search.add_argument("--files", metavar="RE", help=r"only file paths matching, e.g. '\.php$'")
    search.add_argument("--exclude", metavar="RE", help="skip file paths matching")
    search.add_argument(
        "-m", "--matches", type=int, default=0, metavar="N", help="also print the first N matching lines"
    )
    search.add_argument("--offset", type=int, default=0, help="first match to print with --matches")
    search.add_argument(
        "--slugs", action="store_true", help="list every slug with a match, beyond the top 50"
    )
    search.add_argument(
        "--max", type=positive_int, metavar="N", help="cap the matches --slugs reads (default: all)"
    )
    search.set_defaults(run=cmd_search)

    grep = commands.add_parser(
        "grep", parents=[repo, regex], help="regex search inside one extension"
    )
    grep.add_argument("slug")
    grep.add_argument("regex")
    grep.add_argument("--files", metavar="GLOB", help="filename glob, e.g. '*.php'")
    grep.set_defaults(run=cmd_grep)

    info = commands.add_parser("info", parents=[repo], help="version, installs, requirements")
    info.add_argument("slug")
    info.set_defaults(run=cmd_info)

    files = commands.add_parser("files", parents=[repo], help="list an extension's files")
    files.add_argument("slug")
    files.add_argument("--pattern", metavar="GLOB", help="filename glob, e.g. '*.js'")
    files.set_defaults(run=cmd_files)

    read = commands.add_parser("read", parents=[repo], help="print part of a file")
    read.add_argument("slug")
    read.add_argument("path")
    read.add_argument("--start", type=int, default=1, help="first line (default: 1)")
    read.add_argument("--lines", type=int, default=120, help="lines to print, at most 500")
    read.set_defaults(run=cmd_read)

    find = commands.add_parser("find", parents=[repo], help="look up slugs by name")
    find.add_argument("text")
    find.add_argument("--limit", type=int, default=25)
    find.set_defaults(run=cmd_find)

    stats = commands.add_parser("stats", help="how many extensions are indexed")
    stats.set_defaults(run=cmd_stats)

    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
