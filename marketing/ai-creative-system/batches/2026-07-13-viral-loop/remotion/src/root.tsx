import React from 'react';
import {
  AbsoluteFill,
  Composition,
  Easing,
  Img,
  Sequence,
  interpolate,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import {Gif} from '@remotion/gif';
import {Video} from '@remotion/media';

const FPS = 30;
const DURATION = 12 * FPS;

const palette = {
  night: '#12152f',
  nightSoft: '#242852',
  lavender: '#8b83f6',
  lavenderSoft: '#d9d5ff',
  cream: '#fffaf1',
  ink: '#24243c',
  mint: '#61c8ad',
  coral: '#ef7d86',
  gold: '#ffd778',
  white: '#ffffff',
};

const fill: React.CSSProperties = {
  width: '100%',
  height: '100%',
};

const captionStyle: React.CSSProperties = {
  color: palette.white,
  fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
  fontWeight: 800,
  letterSpacing: -2,
  lineHeight: 1.05,
  textAlign: 'center',
  textShadow: '0 5px 18px rgba(0,0,0,.4)',
};

const Background: React.FC<{children: React.ReactNode; tone?: 'night' | 'dawn'}> = ({
  children,
  tone = 'night',
}) => (
  <AbsoluteFill
    style={{
      background:
        tone === 'night'
          ? 'radial-gradient(circle at 50% 24%, #393c78 0%, #1c2047 34%, #10132c 78%)'
          : 'linear-gradient(180deg, #b9dce4 0%, #e8d6c2 50%, #f9f3e9 100%)',
      overflow: 'hidden',
    }}
  >
    {children}
  </AbsoluteFill>
);

const SafeCaption: React.FC<{children: React.ReactNode; size?: number; top?: number}> = ({
  children,
  size = 72,
  top = 280,
}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const enter = spring({frame, fps, config: {damping: 20, stiffness: 180}});
  return (
    <div
      style={{
        ...captionStyle,
        position: 'absolute',
        top,
        left: 88,
        right: 88,
        fontSize: size,
        opacity: enter,
        transform: `translateY(${interpolate(enter, [0, 1], [28, 0])}px) scale(${interpolate(
          enter,
          [0, 1],
          [0.96, 1],
        )})`,
      }}
    >
      {children}
    </div>
  );
};

const Mascot: React.FC<{name: 'tired' | 'proud' | 'sleeping'; top?: number; size?: number}> = ({
  name,
  top = 650,
  size = 660,
}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const enter = spring({frame, fps, config: {damping: 16, stiffness: 140}});
  const float = Math.sin((frame / fps) * Math.PI * 1.25) * 10;
  return (
    <Gif
      src={staticFile(`koala-${name}.gif`)}
      width={size}
      height={size}
      fit="contain"
      style={{
        position: 'absolute',
        top: top + float,
        left: (1080 - size) / 2,
        opacity: enter,
        transform: `scale(${interpolate(enter, [0, 1], [0.84, 1])})`,
        filter: 'drop-shadow(0 28px 32px rgba(7,8,24,.35))',
      }}
    />
  );
};

const AppBadge: React.FC<{light?: boolean}> = ({light = false}) => (
  <div
    style={{
      position: 'absolute',
      bottom: 146,
      left: 0,
      right: 0,
      display: 'flex',
      justifyContent: 'center',
    }}
  >
    <div
      style={{
        display: 'flex',
        alignItems: 'center',
        gap: 18,
        padding: '18px 30px',
        borderRadius: 999,
        color: light ? palette.ink : palette.white,
        background: light ? 'rgba(255,255,255,.84)' : 'rgba(255,255,255,.12)',
        border: `2px solid ${light ? 'rgba(20,20,40,.08)' : 'rgba(255,255,255,.18)'}`,
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        fontWeight: 800,
        fontSize: 36,
      }}
    >
      <span style={{fontSize: 44}}>🐨</span>
      Koala Sleep
    </div>
  </div>
);

const Phone: React.FC<{screen: 'dashboard' | 'stats'; top?: number; scale?: number}> = ({
  screen,
  top = 360,
  scale = 0.82,
}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const enter = spring({frame, fps, config: {damping: 20, stiffness: 160}});
  const width = 630 * scale;
  const height = 1369 * scale;
  return (
    <div
      style={{
        position: 'absolute',
        top,
        left: (1080 - width) / 2,
        width,
        height,
        border: '14px solid #11131e',
        borderRadius: 64 * scale,
        overflow: 'hidden',
        background: '#11131e',
        boxShadow: '0 38px 80px rgba(0,0,0,.36)',
        opacity: enter,
        transform: `translateY(${interpolate(enter, [0, 1], [70, 0])}px) scale(${interpolate(
          enter,
          [0, 1],
          [0.94, 1],
        )})`,
      }}
    >
      <Img
        src={staticFile(screen === 'dashboard' ? 'screen__dashboard-populated.png' : 'screen__stats-populated.png')}
        style={{...fill, objectFit: 'cover'}}
      />
    </div>
  );
};

const Receipt: React.FC = () => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const enter = spring({frame, fps, config: {damping: 18, stiffness: 170}});
  return (
    <div
      style={{
        position: 'absolute',
        top: 410,
        left: 78,
        right: 78,
        padding: '72px 64px 62px',
        borderRadius: 56,
        background: palette.cream,
        color: palette.ink,
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        boxShadow: '0 34px 90px rgba(0,0,0,.34)',
        opacity: enter,
        transform: `rotate(${interpolate(enter, [0, 1], [-4, -1])}deg) scale(${interpolate(
          enter,
          [0, 1],
          [0.82, 1],
        )})`,
      }}
    >
      <div style={{fontSize: 34, color: '#69677f', textTransform: 'uppercase', letterSpacing: 4}}>
        Last night’s receipt
      </div>
      <div style={{fontSize: 74, lineHeight: 1.02, marginTop: 24}}>Kobi waited 1h 17m</div>
      <div style={{height: 4, background: '#e4dfd4', margin: '48px 0'}} />
      {[
        ['Bedtime drift', '+1h 17m'],
        ['Wake-ups noticed', '6'],
        ['Sleep score', '58'],
      ].map(([label, value]) => (
        <div
          key={label}
          style={{display: 'flex', justifyContent: 'space-between', fontSize: 40, marginTop: 28}}
        >
          <span style={{color: '#68657c'}}>{label}</span>
          <strong>{value}</strong>
        </div>
      ))}
      <div
        style={{
          marginTop: 54,
          padding: '28px 32px',
          borderRadius: 30,
          background: '#ebe8ff',
          color: '#514a9d',
          fontSize: 34,
          lineHeight: 1.2,
        }}
      >
        No shame. One earlier start tonight.
      </div>
    </div>
  );
};

const EndCard: React.FC<{line: string; mascot?: 'proud' | 'sleeping'}> = ({line, mascot = 'proud'}) => (
  <Background>
    <SafeCaption top={300} size={76}>
      {line}
    </SafeCaption>
    <Mascot name={mascot} top={670} size={650} />
    <div
      style={{
        position: 'absolute',
        bottom: 280,
        left: 110,
        right: 110,
        color: palette.lavenderSoft,
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        fontSize: 38,
        fontWeight: 700,
        textAlign: 'center',
      }}
    >
      Track tonight with just your phone
    </div>
    <AppBadge />
  </Background>
);

const WaitedHook: React.FC = () => (
  <Background>
    <div
      style={{
        position: 'absolute',
        top: 270,
        left: 100,
        right: 100,
        color: '#bfc4ff',
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        fontSize: 34,
        fontWeight: 800,
        textAlign: 'center',
        textTransform: 'uppercase',
        letterSpacing: 4,
      }}
    >
      Bedtime promise: 11:15 PM
    </div>
    <SafeCaption top={390} size={86}>
      I said “one more TikTok.”
    </SafeCaption>
    <div
      style={{
        position: 'absolute',
        top: 760,
        left: 0,
        right: 0,
        textAlign: 'center',
        color: palette.gold,
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        fontWeight: 900,
        fontSize: 170,
        letterSpacing: -10,
      }}
    >
      1:47
    </div>
    <div
      style={{
        position: 'absolute',
        top: 970,
        left: 0,
        right: 0,
        textAlign: 'center',
        color: palette.white,
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        fontSize: 46,
        fontWeight: 700,
      }}
    >
      my koala kept receipts
    </div>
  </Background>
);

export const KoalaWaited: React.FC = () => (
  <AbsoluteFill>
    <Sequence from={0} durationInFrames={72} premountFor={FPS}>
      <WaitedHook />
    </Sequence>
    <Sequence from={72} durationInFrames={90} premountFor={FPS}>
      <Background>
        <SafeCaption top={280} size={76}>Kobi waited 1h 17m.</SafeCaption>
        <Mascot name="tired" top={650} size={700} />
      </Background>
    </Sequence>
    <Sequence from={162} durationInFrames={108} premountFor={FPS}>
      <Background>
        <Receipt />
      </Background>
    </Sequence>
    <Sequence from={270} durationInFrames={90} premountFor={FPS}>
      <EndCard line="Your sleep habits have a face now." />
    </Sequence>
  </AbsoluteFill>
);

const ReceiptHook: React.FC = () => (
  <Background tone="dawn">
    <SafeCaption top={270} size={80}>
      <span style={{color: palette.ink, textShadow: 'none'}}>my sleep app gave me a receipt</span>
    </SafeCaption>
    <Phone screen="dashboard" top={510} scale={0.86} />
  </Background>
);

export const MorningReceipt: React.FC = () => (
  <AbsoluteFill>
    <Sequence from={0} durationInFrames={78} premountFor={FPS}>
      <ReceiptHook />
    </Sequence>
    <Sequence from={78} durationInFrames={102} premountFor={FPS}>
      <Background>
        <Receipt />
      </Background>
    </Sequence>
    <Sequence from={180} durationInFrames={90} premountFor={FPS}>
      <Background tone="dawn">
        <SafeCaption top={250} size={68}>
          <span style={{color: palette.ink, textShadow: 'none'}}>one weird night. one useful next step.</span>
        </SafeCaption>
        <Phone screen="stats" top={520} scale={0.78} />
      </Background>
    </Sequence>
    <Sequence from={270} durationInFrames={90} premountFor={FPS}>
      <EndCard line="Insight without the guilt trip." mascot="sleeping" />
    </Sequence>
  </AbsoluteFill>
);

const ChallengeBoard: React.FC = () => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  return (
    <Background>
      <SafeCaption top={240} size={72}>trying to make my koala proud for 7 nights</SafeCaption>
      <div
        style={{
          position: 'absolute',
          top: 670,
          left: 90,
          right: 90,
          display: 'flex',
          justifyContent: 'space-between',
        }}
      >
        {Array.from({length: 7}).map((_, index) => {
          const progress = spring({frame: frame - index * 5, fps, config: {damping: 14, stiffness: 180}});
          return (
            <div key={index} style={{textAlign: 'center'}}>
              <div
                style={{
                  width: 102,
                  height: 102,
                  borderRadius: 999,
                  background: index < 6 ? palette.mint : 'rgba(255,255,255,.14)',
                  border: '4px solid rgba(255,255,255,.3)',
                  color: palette.white,
                  display: 'flex',
                  justifyContent: 'center',
                  alignItems: 'center',
                  fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
                  fontSize: 46,
                  fontWeight: 900,
                  transform: `scale(${interpolate(progress, [0, 1], [0.3, 1])})`,
                }}
              >
                {index < 6 ? '✓' : '7'}
              </div>
              <div
                style={{
                  color: '#c8caf7',
                  marginTop: 18,
                  fontFamily: 'Arial, sans-serif',
                  fontSize: 25,
                  fontWeight: 700,
                }}
              >
                N{index + 1}
              </div>
            </div>
          );
        })}
      </div>
      <Mascot name="proud" top={900} size={630} />
      <div
        style={{
          position: 'absolute',
          bottom: 260,
          left: 100,
          right: 100,
          color: palette.lavenderSoft,
          textAlign: 'center',
          fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
          fontWeight: 800,
          fontSize: 40,
        }}
      >
        six tiny wins. one night left.
      </div>
    </Background>
  );
};

export const SevenNightChallenge: React.FC = () => (
  <AbsoluteFill>
    <Sequence from={0} durationInFrames={132} premountFor={FPS}>
      <ChallengeBoard />
    </Sequence>
    <Sequence from={132} durationInFrames={138} premountFor={FPS}>
      <Background tone="dawn">
        <SafeCaption top={250} size={72}>
          <span style={{color: palette.ink, textShadow: 'none'}}>night 7: bedtime before midnight</span>
        </SafeCaption>
        <Phone screen="dashboard" top={520} scale={0.82} />
      </Background>
    </Sequence>
    <Sequence from={270} durationInFrames={90} premountFor={FPS}>
      <EndCard line="One tiny bedtime win tonight." />
    </Sequence>
  </AbsoluteFill>
);

const UGCOverlay: React.FC<{children: React.ReactNode}> = ({children}) => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const enter = spring({frame, fps, config: {damping: 200}});

  return (
    <>
      <div
        style={{
          position: 'absolute',
          inset: '44% 0 0',
          background: 'linear-gradient(180deg, rgba(10,12,28,0) 0%, rgba(10,12,28,.82) 46%, #0d1027 100%)',
        }}
      />
      <div
        style={{
          ...captionStyle,
          position: 'absolute',
          left: 74,
          right: 74,
          bottom: 390,
          fontSize: 70,
          opacity: enter,
          transform: `translateY(${interpolate(enter, [0, 1], [24, 0])}px)`,
        }}
      >
        {children}
      </div>
    </>
  );
};

const UGCSourceScene: React.FC<{
  trimBeforeSeconds: number;
  children: React.ReactNode;
}> = ({trimBeforeSeconds, children}) => {
  const {fps} = useVideoConfig();

  return (
    <AbsoluteFill style={{background: palette.night}}>
      <Video
        src={staticFile('ugc-video-2.mp4')}
        muted
        trimBefore={trimBeforeSeconds * fps}
        style={{...fill, objectFit: 'cover'}}
      />
      <UGCOverlay>{children}</UGCOverlay>
    </AbsoluteFill>
  );
};

const CurrentScreenScene: React.FC = () => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  const enter = spring({frame, fps, config: {damping: 20, stiffness: 170}});
  const float = Math.sin((frame / fps) * Math.PI) * 8;

  return (
    <AbsoluteFill style={{background: palette.night, overflow: 'hidden'}}>
      <Img
        src={staticFile('current-state.png')}
        style={{
          ...fill,
          objectFit: 'cover',
          filter: 'blur(34px)',
          opacity: 0.24,
          transform: 'scale(1.15)',
        }}
      />
      <div
        style={{
          position: 'absolute',
          top: 170,
          left: 82,
          right: 82,
          ...captionStyle,
          fontSize: 68,
        }}
      >
        now I don’t want to disappoint him
      </div>
      <div
        style={{
          position: 'absolute',
          top: 470 + float,
          left: 215,
          width: 650,
          height: 1413,
          borderRadius: 76,
          overflow: 'hidden',
          border: '14px solid #090b17',
          boxShadow: '0 44px 110px rgba(0,0,0,.5)',
          opacity: enter,
          transform: `scale(${interpolate(enter, [0, 1], [0.9, 1])})`,
        }}
      >
        <Img src={staticFile('current-state.png')} style={{...fill, objectFit: 'cover'}} />
      </div>
    </AbsoluteFill>
  );
};

const UGCEndCard: React.FC = () => (
  <Background>
    <SafeCaption top={300} size={88}>meet Kobi 🐨</SafeCaption>
    <Mascot name="proud" top={650} size={680} />
    <div
      style={{
        position: 'absolute',
        bottom: 280,
        left: 100,
        right: 100,
        color: palette.lavenderSoft,
        fontFamily: 'Arial Rounded MT Bold, Arial, sans-serif',
        fontSize: 38,
        fontWeight: 700,
        textAlign: 'center',
      }}
    >
      one tiny bedtime win tonight
    </div>
    <AppBadge />
  </Background>
);

export const CurrentUGCVariation: React.FC = () => (
  <AbsoluteFill>
    <Sequence from={0} durationInFrames={75} premountFor={FPS}>
      <UGCSourceScene trimBeforeSeconds={0}>I downloaded a sleep app…</UGCSourceScene>
    </Sequence>
    <Sequence from={75} durationInFrames={75} premountFor={FPS}>
      <UGCSourceScene trimBeforeSeconds={3.6}>and got emotionally attached to a koala</UGCSourceScene>
    </Sequence>
    <Sequence from={150} durationInFrames={90} premountFor={FPS}>
      <CurrentScreenScene />
    </Sequence>
    <Sequence from={240} durationInFrames={60} premountFor={FPS}>
      <UGCSourceScene trimBeforeSeconds={13.4}>one tiny bedtime win</UGCSourceScene>
    </Sequence>
    <Sequence from={300} durationInFrames={60} premountFor={FPS}>
      <UGCEndCard />
    </Sequence>
  </AbsoluteFill>
);

export const RemotionRoot: React.FC = () => (
  <>
    <Composition id="KoalaWaited" component={KoalaWaited} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} />
    <Composition id="MorningReceipt" component={MorningReceipt} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} />
    <Composition id="SevenNightChallenge" component={SevenNightChallenge} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} />
    <Composition id="CurrentUGCVariation" component={CurrentUGCVariation} durationInFrames={DURATION} fps={FPS} width={1080} height={1920} />
  </>
);
