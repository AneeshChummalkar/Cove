"use client";
import { useSyncExternalStore } from "react";
const lines={signin:["Your day. A little easier.","A little help. A lot of life.","Talk it through with Cove.","Make room for your day."],home:["Your day. A little easier.","Everyday life, with Cove.","A little help. More room.","Your companion for the everyday."]};
function subscribe(){return ()=>{}}
function choose(surface:keyof typeof lines){const list=lines[surface];const k=`cove-headline-${surface}`;let previous=-1;try{previous=Number(sessionStorage.getItem(k)??-1)}catch{}const index=(previous+1)%list.length;try{sessionStorage.setItem(k,String(index))}catch{}return list[index]}
const chosen:Partial<Record<keyof typeof lines,string>>={};
export function CoveHeadline({surface}:{surface:keyof typeof lines}){const text=useSyncExternalStore(subscribe,()=>chosen[surface]??(chosen[surface]=choose(surface)),()=>lines[surface][0]);return <h1>{text}</h1>}
