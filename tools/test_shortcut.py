import sys, plistlib, pathlib
path=pathlib.Path(sys.argv[1])
wf=plistlib.loads(path.read_bytes()); assert 'Watch' in wf['WFWorkflowTypes']
steps=wf['WFWorkflowActions']; stack=[]; ids=set(); options=[]; checks=[]
for i,a in enumerate(steps):
    name=a['WFWorkflowActionIdentifier'].removeprefix('is.workflow.actions.'); p=a['WFWorkflowActionParameters']
    def visit(x):
        if isinstance(x,dict):
            if 'OutputUUID' in x:assert x['OutputUUID'] in ids,(i,x)
            for v in x.values():visit(v)
        if isinstance(x,list):
            for v in x:visit(v)
    visit(p)
    if 'UUID' in p:assert p['UUID'] not in ids; ids.add(p['UUID'])
    if 'WFControlFlowMode' in p:
        group=(name,p['GroupingIdentifier']);mode=p['WFControlFlowMode']
        if mode==0:stack.append(group)
        elif mode==1:assert stack[-1]==group;options.append(p.get('WFMenuItemTitle'))
        else: assert mode==2 and stack.pop()==group
    if name=='downloadurl':
        assert p['WFHTTPMethod']=='POST';checks.append(p['WFURL']['Value']['string'].split('/')[-1])
assert not stack and len(options)>=4 and len(set(options))==len(options)
if checks:
    assert set(checks)=={'us','them','score','undo','confirm'}
    q,=wf['WFWorkflowImportQuestions'];assert q['ActionIndex']==0 and q['ParameterKey']=='WFTextActionText'
else: assert not wf['WFWorkflowImportQuestions'] and all('url' not in a['WFWorkflowActionIdentifier'] for a in steps)
print(path.name,len(steps),options,checks)
