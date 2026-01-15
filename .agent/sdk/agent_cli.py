import sys
import json
import argparse
from pathlib import Path
import os

# Ensure we can import AgentSDK
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from AgentSDK import SemanticSearch, ContextInjector, AgentSDK

def main():
    parser = argparse.ArgumentParser(description="Agent SDK CLI Interface")
    subparsers = parser.add_subparsers(dest="command", help="Command to run")

    # Command: search-lessons
    search_parser = subparsers.add_parser("search-lessons", help="Search lessons semantically")
    search_parser.add_argument("query", help="Search query")
    search_parser.add_argument("--limit", type=int, default=5, help="Max results")

    # Command: get-context
    context_parser = subparsers.add_parser("get-context", help="Get context for a task")
    context_parser.add_argument("task", help="Task description")

    # Command: index-lessons
    subparsers.add_parser("index-lessons", help="Force re-indexing of lessons")

    args = parser.parse_args()

    if args.command == "search-lessons":
        searcher = SemanticSearch()
        # Ensure we have lessons indexed
        sdk = AgentSDK()
        lessons_data = sdk.list_lessons()
        
        results = searcher.search_semantic(args.query, lessons_data.get("lessons", []), limit=args.limit)
        print(json.dumps(results, indent=2))

    elif args.command == "get-context":
        injector = ContextInjector()
        context = injector.get_context_for_task(args.task)
        print(json.dumps(context, indent=2))

    elif args.command == "index-lessons":
        sdk = AgentSDK()
        result = sdk.index_lessons()
        print(json.dumps(result, indent=2))

    else:
        parser.print_help()

if __name__ == "__main__":
    main()
