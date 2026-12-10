# Reescribe el bloque de retarget (bone map Mixamo + fix_silhouette) de los .glb.import de survivor_*.
# Los .import no van a git, así que esto regenera la configuración en un clon limpio.
# Uso: python tools/set_survivor_import.py 30.0   (luego: godot --headless --path . --import)
import glob,re,sys
thr=sys.argv[1]; flt=sys.argv[2] if len(sys.argv)>2 else ''
blk='''_subresources={
"nodes": {
"PATH:SurvivorRig/Skeleton3D": {
"retarget/bone_map": Resource("res://assets/animations/bonemaps/mixamo_bonemap.tres"),
"retarget/rest_fixer/fix_silhouette/enable": true,
%s"retarget/rest_fixer/fix_silhouette/threshold": %s
}
}
}''' % (('"retarget/rest_fixer/fix_silhouette/filter": PackedStringArray(%s),\n' % flt) if flt else '', thr)
for f in glob.glob('assets/models_v3/characters/survivor_*.glb.import'):
    s=open(f,encoding='utf-8').read()
    s=re.sub(r'_subresources=\{.*?\n\}\n\}\n\}',lambda m: blk,s,flags=re.S)
    open(f,'w',encoding='utf-8',newline='').write(s)
