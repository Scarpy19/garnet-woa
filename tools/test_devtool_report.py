"""python3 -I tools/test_devtool_report.py: a failed, crashed or garbled CTS case must never disappear from the summary."""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent / 'pc'))
from devtool_report import cts, vuids
ok = "Test case 'a'..\n  Pass (OK)\n\n"
assert cts(ok) == ['Pass 1']
assert cts(ok + "Test case 'b'..\nsome driver text\n  Fail (bad)\n") == ['Fail 1 Pass 1', 'Fail b: bad']
assert any('NoResult' in x for x in cts(ok + "Test case 'c'..\n"))
assert cts('') == ['NO CASE RAN']
assert vuids('Validation Error: [ VUID-x-1 ] | m\nValidation Error: [ VUID-x-1 ] | m\n') == ['2x VUID-x-1']
print('ok')
