"""Build two plain workflows. Only distribute after `shortcuts sign` on macOS."""
import plistlib, pathlib, uuid
out=pathlib.Path('build/unsigned');out.mkdir(parents=True,exist_ok=True)
def uid():return str(uuid.uuid4()).upper()
def add(name,**p):
    p.setdefault('UUID',uid());actions.append({'WFWorkflowActionIdentifier':'is.workflow.actions.'+name,'WFWorkflowActionParameters':p});return p['UUID']
def ref(v):return {'Type':'Variable','VariableName':v}
def val(v):return {'Value':ref(v),'WFSerializationType':'WFTextTokenAttachment'}
def text(*parts):
    s='';refs={}
    for i,part in enumerate(parts):
        if i%2:
            refs['{%d, 1}'%(len(s.encode('utf-16-le'))//2)]=ref(part);s+='\ufffc'
        else:s+=part
    return {'Value':{'string':s,'attachmentsByRange':refs},'WFSerializationType':'WFTextTokenString'}
def assign(label,output):
    add('setvariable',WFVariableName=label,WFInput={'WFSerializationType':'WFTextTokenAttachment','Value':{'Type':'ActionOutput','OutputUUID':output}})
def start(name,**kw):
    g=uid();add(name,GroupingIdentifier=g,WFControlFlowMode=0,**kw);return (name,g)
def end(group):add(group[0],GroupingIdentifier=group[1],WFControlFlowMode=2)
def menu(prompt,items,body):
    repeat=start('repeat.count',WFRepeatCount=300)
    choose=start('choosefrommenu',WFMenuPrompt=prompt,WFMenuItems=list(items))
    for title,op in items.items():
        add('choosefrommenu',GroupingIdentifier=choose[1],WFControlFlowMode=1,WFMenuItemTitle=title)
        if op=='exit':add('exit')
        else:body(op)
    end(choose);end(repeat)
def save(name,questions):
    workflow=dict(WFWorkflowActions=actions,WFWorkflowName=name,WFWorkflowClientVersion='2600.0.5',WFWorkflowMinimumClientVersion=900,WFWorkflowMinimumClientVersionString='900',WFWorkflowIcon=dict(WFWorkflowIconStartColor=4251333119,WFWorkflowIconGlyphNumber=61440),WFWorkflowTypes=['Watch','WFWorkflowTypeShowInSearch'],WFWorkflowImportQuestions=questions,WFWorkflowInputContentItemClasses=[],WFWorkflowOutputContentItemClasses=[],WFWorkflowHasShortcutInputVariables=False)
    (out/(name+'.shortcut')).write_bytes(plistlib.dumps(workflow,fmt=plistlib.FMT_BINARY,sort_keys=False))

def call(op):
    result=add('downloadurl',WFHTTPMethod='POST',WFHTTPBodyType='JSON',WFURL=text('','Адрес','/'+op),WFJSONValues={'WFSerializationType':'WFDictionaryFieldValue','Value':{'WFDictionaryFieldValueItems':[]}})
    assign('Табло',result)
actions=[]
assign('Адрес',add('gettext',WFTextActionText=''))
call('score')
menu(text('','Табло',''),{'+1 нам':'us','+1 сопернику':'them','Отменить очко':'undo','Показать счёт':'score','Смена · готово':'confirm','Закрыть пульт':'exit'},call)
save('Счет Пульт',[dict(ActionIndex=0,Category='Parameter',ParameterKey='WFTextActionText',Text='Вставьте адрес из «Счет» → матч → … → Пульт Wi-Fi. Без пробелов и без / в конце.',DefaultValue='')])

actions=[]
def reset():
    for v in ['Мы','Они']:assign(v,add('number',WFNumberActionNumber='0'))
def adjust(op):
    if op=='reset':reset();return
    team,sign=op
    def math():assign(team,add('math',WFInput=val(team),WFMathOperation=sign,WFMathOperand=1))
    if sign=='+':math();return
    check=start('conditional',WFInput={'Type':'Variable','Variable':val(team)},WFCondition=2,WFNumberValue=0)
    math();end(check)
reset()
menu(text('Мы   ','Мы',' : ','Они','   Они'),{'+1 нам':('Мы','+'),'+1 сопернику':('Они','+'),'−1 нам':('Мы','-'),'−1 сопернику':('Они','-'),'Новая партия':'reset','Выйти':'exit'},adjust)
save('Счет Мини',[])
