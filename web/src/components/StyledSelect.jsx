import React, { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Check, ChevronDown } from 'lucide-react';

export default function StyledSelect({ value, options = [], onChange, placeholder = 'Select...', style }) {
  const [open, setOpen] = useState(false);
  const wrapRef = useRef(null);

  const selected = options.find((o) => String(o.value ?? o.id) === String(value));
  const displayLabel = selected ? (selected.label ?? selected.name) : placeholder;

  useEffect(() => {
    if (!open) return undefined;
    const onDown = (e) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target)) setOpen(false);
    };
    document.addEventListener('pointerdown', onDown);
    return () => document.removeEventListener('pointerdown', onDown);
  }, [open]);

  return (
    <div className="sselect-wrap" ref={wrapRef} style={style}>
      <button
        type="button"
        className={`sselect-trigger ${open ? 'open' : ''}`}
        onClick={() => setOpen((o) => !o)}
        aria-expanded={open}
      >
        <span className="sselect-value">{displayLabel}</span>
        <ChevronDown size={17} className={`sselect-chev ${open ? 'open' : ''}`} />
      </button>

      <AnimatePresence>
        {open && (
          <motion.div
            className="sselect-menu"
            initial={{ opacity: 0, y: -6, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -6, scale: 0.97 }}
            transition={{ duration: 0.14, ease: [0.22, 1, 0.36, 1] }}
          >
            {options.map((opt) => {
              const val = opt.value ?? opt.id;
              const lbl = opt.label ?? opt.name;
              const active = String(val) === String(value);
              return (
                <button
                  key={String(val)}
                  type="button"
                  className={`sselect-opt ${active ? 'active' : ''}`}
                  onClick={() => {
                    onChange(val);
                    setOpen(false);
                  }}
                >
                  <span>{lbl}</span>
                  {active && <Check size={16} />}
                </button>
              );
            })}
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}
