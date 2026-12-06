"""Simple-path key equality/last-key semantics and complete length behavior."""
import argparse,hashlib,json,os,pathlib,shutil,subprocess,tempfile
parser=argparse.ArgumentParser();parser.add_argument('binary');parser.add_argument('--report');args=parser.parse_args()
binary=shutil.which(args.binary) if not os.path.dirname(args.binary) else str(pathlib.Path(args.binary).resolve())
if not binary:raise SystemExit('Binary not found')
cases=[
 ('duplicate plain','{"a":1,"a":2}', '.a', 2),
 ('duplicate escaped first',r'{"\u0061":1,"a":2}', '.a', 2),
 ('duplicate escaped last',r'{"a":1,"\u0061":2}', '.a', 2),
 ('escaped prefix is not equal',r'{"\u0061b":7}', '.a', None),
 ('plain prefix is not equal','{"ab":7}', '.a', None),
 ('escaped suffix distinct',r'{"\u0061b":7,"a":3}', '.a', 3),
 ('late prefix does not overwrite',r'{"a":3,"\u0061b":7}', '.a', 3),
 ('nested duplicate parent','{"a":{"b":1},"a":{"b":2}}', '.a.b', 2),
 ('nested duplicate child','{"a":{"b":1,"b":2}}', '.a.b', 2),
 ('last null wins','{"a":{"b":1},"a":null}', '.a', None),
 ('last array wins','{"a":[1],"a":[2,3]}', '.a[1]', 3),
 ('stream duplicate fields','[{"a":1,"a":2},{"a":3,"a":4}]', '.[] | .a', [2,4]),
 ('root unique object length','{"a":1,"a":2}', 'length', 1),
 ('root escaped unique length',r'{"a":1,"\u0061":2}', 'length', 1),
 ('nested duplicate length','{"a":{"b":1,"b":2}}', '.a | length', 1),
 ('last array length','{"a":[1],"a":[2,3]}', '.a | length', 2),
 ('positive numeric length','2', 'length', 2),
 ('negative numeric length','-3', 'length', 3),
 ('path numeric length','{"a":2}', '.a | length', 2),
 ('null length','null', 'length', 0),
 ('array length','[1,2,3]', 'length', 3),
 ('Unicode string length','"한글🔧"', 'length', 3),
 ('empty object length','{}', 'length', 0),
 ('escaped NUL distinct',r'{"a\u0000b":7,"a":3}', '.a', 3),
 ('escaped Korean key',r'{"\ud55c":7}', '.["한"]', 7),
 ('Unicode prefix distinct',r'{"\u0061\ud55c":7}', '.a', None),
 ('long escaped key', '{"\\u0061'+'a'*600+'":7}', '.'+'a'*601, 7),
 ('long escaped prefix distinct', '{"\\u0061'+'a'*601+'":7}', '.'+'a'*601, None),
 ('long Unicode length',json.dumps('한🔧'*11000,ensure_ascii=False), 'length', 22000),
 ('computed positive integer','1000000', '. + 0', 1000000),
 ('computed negative integer','-1000000', '. + 0', -1000000),
 ('computed fractional control','1.25', '. + 0', 1.25),
 ('safe integer boundary','9007199254740991', '. + 0', 9007199254740991),
 ('empty object path','{}', '.a', None),
 ('unique ordinary nested path','{"a":{"b":5},"c":2}', '.a.b', 5),
]
records=[]
scratch=pathlib.Path(__file__).resolve().parent/'object-path-scratch';scratch.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(prefix='paths 한글 ',dir=scratch) as tmp:
    document=pathlib.Path(tmp)/'input with spaces.json'
    for name,text,filt,expected in cases:
        data=text.encode();document.write_bytes(data)
        values=expected if name=='stream duplicate fields' else [expected]
        want=b''.join((json.dumps(v,ensure_ascii=False,separators=(',',':'))+'\n').encode() for v in values)
        for mode,extra,payload in [('stdin',[],data),('file',[str(document)],None)]:
            result=subprocess.run([binary,'-c',filt,*extra],input=payload,capture_output=True,timeout=15)
            passed=(result.returncode==0 and result.stdout==want and not result.stderr)
            rec={'name':name,'mode':mode,'passed':passed,'exit':result.returncode,'input_sha256':hashlib.sha256(data).hexdigest(),'stdout_sha256':hashlib.sha256(result.stdout).hexdigest()}
            if not passed:rec.update(expected=want.decode(),actual=result.stdout.decode(errors='replace'),stderr=result.stderr.decode(errors='replace'))
            records.append(rec)
proof={'passed':all(x['passed'] for x in records),'cases':len(records),'passed_cases':sum(x['passed'] for x in records),'results':records}
if args.report:pathlib.Path(args.report).write_bytes((json.dumps(proof,ensure_ascii=False,indent=2)+'\n').encode())
print(json.dumps(proof,ensure_ascii=True))
if not proof['passed']:raise SystemExit(1)
