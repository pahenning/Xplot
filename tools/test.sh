#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export TZ=UTC

# Require XML support so the six optional assertions cannot silently skip.
perl -MYAML::Tiny -MXML::LibXML -MTest::More -e 'print "Perl $^V, YAML::Tiny $YAML::Tiny::VERSION, XML::LibXML $XML::LibXML::VERSION\n"'

tests=lib/Xplot/tests
tap=()
for file in "$tests"/test*.pl; do
  case "${file##*/}" in
    test_bridge.pl|test_filelog_adapter.pl) continue ;;
    *) tap+=("$file") ;;
  esac
done

# Run both formats even after a failure, preserving a failing exit status.
status=0
prove -Ilib "${tap[@]}" || status=1
for file in "$tests"/test_bridge.pl "$tests"/test_filelog_adapter.pl; do
  echo "Running $file"
  perl -Ilib "$file" || status=1
done
exit "$status"
