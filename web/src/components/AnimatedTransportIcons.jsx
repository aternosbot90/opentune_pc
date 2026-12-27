import React from 'react';
import { AnimatePresence, motion } from 'framer-motion';

const TRANSPORT = '2 0 28 28';
const SPRING = { type: 'spring', stiffness: 420, damping: 24, mass: 0.7 };

const FORWARD_FULL =
  'M18.14 20.68c.365 0 .672-.107 1.038-.323l8.508-4.997c.623-.365.938-.814.938-1.37 0-.564-.307-.988-.938-1.361l-8.508-4.997c-.366-.216-.68-.324-1.046-.324-.73 0-1.337.556-1.337 1.569v4.773c-.108-.399-.406-.73-.904-1.021L7.382 7.632c-.357-.216-.672-.324-1.037-.324-.73 0-1.345.556-1.345 1.569v10.235c0 1.013.614 1.569 1.345 1.569.365 0 .68-.108 1.037-.324l8.509-4.997c.49-.29.796-.631.904-1.038v4.79c0 1.013.615 1.569 1.345 1.569z';

const SHUFFLE_FULL =
  'M20.767 20.44a.81.81 0 00.49-.183l2.58-2.174c.316-.266.316-.681 0-.955l-2.58-2.183a.81.81 0 00-.49-.183c-.415 0-.673.258-.673.673v1.245h-1.162c-.739 0-1.195-.233-1.718-.847l-1.527-1.801 1.527-1.81c.54-.63.946-.847 1.677-.847h1.203v1.279c0 .407.258.664.673.664a.801.801 0 00.49-.174l2.58-2.175c.316-.266.316-.69 0-.955l-2.58-2.183a.761.761 0 00-.49-.183c-.415 0-.673.258-.673.665v1.386h-1.212c-1.228 0-1.992.34-2.863 1.386l-1.412 1.668-1.469-1.751c-.805-.946-1.569-1.303-2.747-1.303H8.896c-.53 0-.896.348-.896.838s.365.838.896.838h1.437c.697 0 1.162.225 1.685.847l1.519 1.801-1.52 1.81c-.53.623-.954.847-1.643.847H8.896c-.53 0-.896.348-.896.838s.365.838.896.838h1.536c1.179 0 1.901-.356 2.706-1.303l1.478-1.751 1.444 1.718c.822.98 1.627 1.336 2.822 1.336h1.212v1.412c0 .415.258.672.673.672z';
const SHUFFLE_STRAND_TOP =
  'M8.85 10.375H10.42C11.55 10.375 12.1 10.95 12.77 11.81L16.47 16.19C17.14 17.05 17.7 17.625 18.95 17.625H20.8';
const SHUFFLE_STRAND_BOTTOM =
  'M8.85 17.625H10.42C11.55 17.625 12.1 17.05 12.77 16.19L16.47 11.81C17.14 10.95 17.7 10.375 18.95 10.375H20.8';
const SHUFFLE_HEAD_TOP =
  'M20.767 13.462a.801.801 0 00.49-.174l2.58-2.175c.316-.266.316-.69 0-.955l-2.58-2.183a.761.761 0 00-.49-.183c-.415 0-.673.258-.673.665v4.34c0 .407.258.665.673.665z';
const SHUFFLE_HEAD_BOTTOM =
  'M20.767 20.44a.81.81 0 00.49-.183l2.58-2.174c.316-.266.316-.681 0-.955l-2.58-2.183a.81.81 0 00-.49-.183c-.415 0-.673.258-.673.673v4.34c0 .415.258.672.673.672z';

const REPEAT_ARROWS =
  'M9.545 14.272a.856.856 0 00.863-.855v-.448c0-1.004.706-1.677 1.785-1.677h5.005v1.362c0 .407.258.664.673.664a.745.745 0 00.49-.183l2.581-2.166c.316-.266.316-.69 0-.955l-2.581-2.183a.745.745 0 00-.49-.183c-.415 0-.672.258-.672.665v1.294h-4.881c-2.217 0-3.628 1.254-3.628 3.213v.597c0 .474.382.855.855.855zm4.864 5.952c.407 0 .664-.257.664-.664v-1.303h4.881c2.225 0 3.628-1.254 3.628-3.213v-.597a.854.854 0 10-1.71 0v.448c0 1.004-.714 1.677-1.793 1.677h-5.006v-1.353c0-.407-.257-.664-.664-.664a.767.767 0 00-.498.182l-2.573 2.175c-.324.257-.315.68 0 .946l2.573 2.192a.807.807 0 00.498.174z';
const REPEAT_ONE_ARROWS =
  'M9.545 14.273a.84.84 0 00.863-.856v-.448c0-1.004.706-1.677 1.785-1.677h3.403v1.362c0 .407.258.664.673.664a.745.745 0 00.49-.183l2.581-2.166c.316-.266.316-.69 0-.955L16.76 7.831a.745.745 0 00-.49-.183c-.415 0-.673.258-.673.665v1.294h-3.278c-2.217 0-3.628 1.254-3.628 3.213v.597c0 .49.374.855.855.855zm4.864 5.951c.407 0 .664-.257.664-.664v-1.303h4.881c2.225 0 3.628-1.254 3.628-3.213v-.597a.838.838 0 00-.855-.855.833.833 0 00-.855.855v.448c0 1.004-.714 1.677-1.793 1.677h-5.006v-1.353c0-.407-.257-.664-.664-.664a.767.767 0 00-.498.182l-2.573 2.175c-.324.257-.315.68 0 .946l2.573 2.192a.807.807 0 00.498.174z';
const REPEAT_ONE_BADGE =
  'M22.752 12.313c.473 0 .747-.257.747-.771V8.503c0-.54-.357-.904-.888-.904-.44 0-.698.14-1.038.398l-.838.656c-.2.15-.266.299-.266.473 0 .257.19.465.498.465.133 0 .24-.042.349-.125l.614-.514h.058v2.59c0 .514.274.771.764.771z';

export function AnimatedIcon({ children, active = false, pulse = 0, className = '' }) {
  return (
    <motion.span
      key={pulse || undefined}
      className={className}
      style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}
      initial={pulse ? { scale: 0.82 } : false}
      animate={{ scale: active ? [1, 1.24, 1] : 1 }}
      whileHover={{ scale: 1.14 }}
      whileTap={{ scale: 0.84 }}
      transition={SPRING}
    >
      {children}
    </motion.span>
  );
}

export function BcPlayPauseIcon({ playing, size = 28 }) {
  return (
    <span className="bc-morph-wrap" aria-hidden="true" style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>
      <AnimatePresence mode="wait" initial={false}>
        {playing ? (
          <motion.svg
            key="pause"
            width={size}
            height={size}
            viewBox={TRANSPORT}
            fill="currentColor"
            initial={{ scale: 0.55, opacity: 0, rotate: -35 }}
            animate={{ scale: 1, opacity: 1, rotate: 0 }}
            exit={{ scale: 0.55, opacity: 0, rotate: 35 }}
            transition={SPRING}
          >
            <path d="M13.293 22.772c.955 0 1.436-.481 1.436-1.436V6.677c0-.98-.481-1.427-1.436-1.427h-2.457c-.954 0-1.436.473-1.436 1.427v14.66c-.008.954.473 1.435 1.436 1.435h2.457zm7.87 0c.954 0 1.427-.481 1.427-1.436V6.677c0-.98-.473-1.427-1.428-1.427h-2.465c-.955 0-1.428.473-1.428 1.427v14.66c0 .954.473 1.435 1.428 1.435h2.465z" />
          </motion.svg>
        ) : (
          <motion.svg
            key="play"
            width={size}
            height={size}
            viewBox={TRANSPORT}
            fill="currentColor"
            initial={{ scale: 0.55, opacity: 0, rotate: 35 }}
            animate={{ scale: 1, opacity: 1, rotate: 0 }}
            exit={{ scale: 0.55, opacity: 0, rotate: -35 }}
            transition={SPRING}
          >
            <path d="M10.345 23.287c.415 0 .763-.15 1.22-.407l12.742-7.404c.838-.481 1.178-.855 1.178-1.46 0-.599-.34-.972-1.178-1.462L11.565 5.158c-.457-.265-.805-.407-1.22-.407-.789 0-1.345.606-1.345 1.57V21.71c0 .971.556 1.577 1.345 1.577z" />
          </motion.svg>
        )}
      </AnimatePresence>
    </span>
  );
}

export function BcForwardIcon({ size = 24, pulse = 0 }) {
  return (
    <motion.svg
      key={`fwd-${pulse}`}
      width={size}
      height={size}
      viewBox={TRANSPORT}
      fill="currentColor"
      aria-hidden="true"
      initial={pulse > 0 ? { x: 0, scale: 1 } : false}
      animate={pulse > 0 ? { x: [0, 5, 0], scale: [1, 1.14, 1] } : { x: 0, scale: 1 }}
      transition={{ duration: 0.32, ease: [0.22, 1, 0.36, 1] }}
    >
      <path d={FORWARD_FULL} />
    </motion.svg>
  );
}

export function BcBackwardIcon({ size = 24, pulse = 0 }) {
  return (
    <span style={{ display: 'inline-flex', transform: 'scaleX(-1)' }}>
      <BcForwardIcon size={size} pulse={pulse} />
    </span>
  );
}

export function BcShuffleIcon({ size = 22, pulse = 0 }) {
  return (
    <motion.svg
      key={`shuf-${pulse}`}
      width={size}
      height={size}
      viewBox={TRANSPORT}
      fill="currentColor"
      aria-hidden="true"
      whileHover={{ scale: 1.12 }}
      transition={SPRING}
    >
      {pulse === 0 ? (
        <path d={SHUFFLE_FULL} />
      ) : (
        <g>
          <motion.path
            d={SHUFFLE_STRAND_TOP}
            fill="none"
            stroke="currentColor"
            strokeWidth={1.68}
            strokeLinecap="round"
            strokeLinejoin="round"
            initial={{ pathLength: 0 }}
            animate={{ pathLength: 1 }}
            transition={{ duration: 0.32, ease: 'easeOut' }}
          />
          <motion.path
            d={SHUFFLE_STRAND_BOTTOM}
            fill="none"
            stroke="currentColor"
            strokeWidth={1.68}
            strokeLinecap="round"
            strokeLinejoin="round"
            initial={{ pathLength: 0 }}
            animate={{ pathLength: 1 }}
            transition={{ duration: 0.32, delay: 0.08, ease: 'easeOut' }}
          />
          <motion.g
            initial={{ scale: 0.5, opacity: 0 }}
            animate={{ scale: 1, opacity: 1 }}
            transition={{ delay: 0.16, ...SPRING }}
          >
            <path d={SHUFFLE_HEAD_TOP} />
            <path d={SHUFFLE_HEAD_BOTTOM} />
          </motion.g>
        </g>
      )}
    </motion.svg>
  );
}

export function BcRepeatIcon({ size = 22, mode = 'none', pulse = 0 }) {
  const isOne = mode === 'one';
  return (
    <svg width={size} height={size} viewBox={TRANSPORT} fill="currentColor" aria-hidden="true">
      <motion.g
        key={`rep-${pulse}`}
        style={{ transformOrigin: '14px 14px' }}
        initial={pulse > 0 ? { rotate: 0, scale: 0.9 } : false}
        animate={pulse > 0 ? { rotate: 360, scale: 1 } : { rotate: 0, scale: 1 }}
        transition={{ duration: 0.42, ease: [0.22, 1, 0.36, 1] }}
      >
        <path d={isOne ? REPEAT_ONE_ARROWS : REPEAT_ARROWS} />
      </motion.g>
      <AnimatePresence>
        {isOne && (
          <motion.path
            key="rep-one-badge"
            d={REPEAT_ONE_BADGE}
            initial={{ scale: 0, opacity: 0 }}
            animate={{ scale: 1, opacity: 1 }}
            exit={{ scale: 0, opacity: 0 }}
            transition={SPRING}
          />
        )}
      </AnimatePresence>
    </svg>
  );
}
