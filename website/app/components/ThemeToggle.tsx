"use client";
import { useEffect, useState } from "react";

export function ThemeToggle(){
  const [theme,setTheme]=useState<"light"|"dark">("light");
  useEffect(()=>{const saved=localStorage.getItem("cove-theme");const next=saved==="dark"||saved==="light"?saved:window.matchMedia("(prefers-color-scheme: dark)").matches?"dark":"light";setTheme(next);document.documentElement.dataset.theme=next},[]);
  function toggle(){const next=theme==="light"?"dark":"light";setTheme(next);document.documentElement.dataset.theme=next;localStorage.setItem("cove-theme",next)}
  return <button className="theme-toggle" type="button" onClick={toggle} aria-label={`Use ${theme==="light"?"dark":"light"} theme`}><span aria-hidden="true">{theme==="light"?"◐":"☼"}</span></button>
}
