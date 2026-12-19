import { chromium } from 'playwright-core';
import { spawn } from 'node:child_process';
import { once } from 'node:events';

const portrait = process.argv.includes('--portrait');
const draft = process.argv.includes('--draft');
const [width,height] = portrait ? [1080,1920] : [1920,1080];
const viewport = draft ? {width:width/2,height:height/2} : {width,height};
const name = draft ? 'extended-draft' : portrait ? 'tabcut-extended-vertical' : 'tabcut-extended';
const browser = await chromium.launch({channel:'chrome',headless:true});
try {
  const page = await browser.newPage({viewport});
  await page.goto(new URL('./index.html?render', import.meta.url).href);
  await page.evaluate(async () => { await document.fonts.ready; await Promise.all([...document.images].map(img=>img.decode())); });
  const mix = '[1:a]atempo=0.84,adelay=450,apad,atrim=duration=41[first];[3:a]adelay=41000,apad,atrim=duration=134[second];[2:a]aloop=loop=-1:size=1808100,atrim=duration=134,volume=0.35[sfx];[first][second][sfx]amix=inputs=3:normalize=0,alimiter=limit=0.9';
  const encoder = spawn('ffmpeg',['-hide_banner','-loglevel','error','-y','-f','image2pipe','-framerate','15','-vcodec','mjpeg','-i','pipe:0','-i','assets/narration.mp3','-i','assets/cues.wav','-i','assets/extra.m4a','-filter_complex',mix,'-t','134','-r','30','-c:v','libx264','-preset','fast','-crf','19','-pix_fmt','yuv420p','-c:a','aac','-movflags','+faststart','out/'+name+'.mp4'],{stdio:['pipe','inherit','inherit']});
  const end = once(encoder,'exit');
  const beats = [0,6,10,14,19,24,32,37,41,48,55,62,69,76,83,90,97,104,111,118,126];
  let picture;
  for(let frame=0;frame<2010;frame++){
    const beat = beats.findLast(beat => beat * 15 <= frame);
    const within = frame - beat * 15;
    if (within <= 15 || within % 3 === 0 || (beat === 19 && within >= 30 && within <= 40)) {
      await page.evaluate(time => window.renderAt(time), frame/15);
      picture=await page.screenshot({type:'jpeg',quality:93});
    }
    if(!encoder.stdin.write(picture)) await once(encoder.stdin,'drain');
  }
  encoder.stdin.end();
  const [code]=await end;
  if(code!==0) throw new Error('FFmpeg exited with '+code);
} finally { await browser.close(); }
