import os, shutil, subprocess, sys, time
from pathlib import Path
sim=['xcrun','simctl']; device=sys.argv[1]; app='local.private.darkengine.thief2'
temp=Path(os.environ['RUNNER_TEMP']); data=Path(subprocess.check_output(sim+['get_app_container',device,app,'data'],text=True).strip())
game=data/'Documents/Thief2';shutil.copytree(temp/'demo-game', game)
os.link(game/'miss11.mis',game/'miss8.mis')
(game/'darkinst.cfg').write_text("resname_base .\nload_path .\nscript_module_path .\nlanguage english\n")
for mode,args,direct in [('original',['mission_loop_test=11','mission_loop_test_file=miss11.mis'],False),('enhanced',['mission_loop_test=11','mission_loop_test_file=miss11.mis'],False),('original',['quickstart=miss11.mis'],True)]:
    log=data/'Documents/Thief2-last-launch.log'
    diagnostic=data/'tmp/engine.log'; capture=data/'tmp/frame.bmp'
    for f in [log,diagnostic,capture]:f.unlink(missing_ok=True)
    env=dict(os.environ,SIMCTL_CHILD_THIEF_TEST_RENDERER=mode,SIMCTL_CHILD_DARK_DIAGNOSTICS_PATH=str(diagnostic),SIMCTL_CHILD_DARK_RENDER_CAPTURE=str(capture),SIMCTL_CHILD_DARK_RENDER_CAPTURE_FRAME='5')
    if direct:env['SIMCTL_CHILD_DARK_GL_DIRECT']='1'
    subprocess.run(sim+['launch','--terminate-running-process',device,app,'skip_intro',*args],env=env,check=True)
    for _ in range(65):
        time.sleep(1)
        if capture.exists(): break
    print(mode,args,'DARK_GL_DIRECT',direct,flush=True)
    for f in [log,diagnostic]:
        if f.exists():
            lines=f.read_text(errors='replace').splitlines()
            for line in lines:
                if any(x in line.lower() for x in ['[error',' error','[warn','failed:', 'failed to', 'mission-loop-test','chunk-reader','mission-data','default database','camera at','out of world','reader]', 'summary:','picture taken','enhanced lighting','shader','iphone gl','apple software','preparing mission','entering gameplay']):
                    if 'relative pointer' not in line: print(line[:600], flush=True)
            if f==diagnostic:print('END: ',*lines[-6:],sep='\n')
    if capture.exists():subprocess.run([str(temp/'visible-frame'),str(capture),'mission'])
    shot=temp/'screen.png';subprocess.run(sim+['io',device,'screenshot',str(shot)],check=True);subprocess.run([str(temp/'visible-frame'),str(shot),'mission'])
    subprocess.run(sim+['terminate',device,app])
