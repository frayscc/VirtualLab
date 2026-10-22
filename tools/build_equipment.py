"""Original laboratory equipment based on user-supplied multi-angle product references. Blender 5.2: blender -b --python tools/build_equipment.py.
SI metres, Blender Z-up -> glTF/Godot Y-up. No PDF images or external textures.
"""
import bpy
import math
import json
import sys
from pathlib import Path
from mathutils import Vector

OUTPUT = Path(__file__).resolve().parents[1] / 'assets/models'
OUTPUT.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for data in list(bpy.data.materials):
    bpy.data.materials.remove(data)


def material(name, color, metal=0, roughness=0.45, alpha=1):
    rgb = [int(color[i:i+2], 16)/255 for i in (0, 2, 4)]
    rgb = [c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in rgb]
    m = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0, 0):
        m.use_nodes = True
    p = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if p is None:
        p = m.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
        output = m.node_tree.nodes.new('ShaderNodeOutputMaterial')
        m.node_tree.links.new(p.outputs['BSDF'], output.inputs['Surface'])
    p.inputs['Base Color'].default_value = (*rgb, alpha)
    p.inputs['Metallic'].default_value = metal
    p.inputs['Roughness'].default_value = roughness
    p.inputs['Alpha'].default_value = alpha
    m.diffuse_color = (*rgb, alpha)
    if alpha < 1:
        m.surface_render_method = 'DITHERED'
    return m

M = {
    'base': material('Moulded_Black_ABS', '181C20', roughness=.76),
    'dark': material('Dark_Rubber', '2A3036', roughness=.75),
    'silver': material('Brushed_Metal', 'C3C8CC', .85, .42),
    'red': material('Red_BindingPost', 'BF151B', roughness=.64),
    'gold': material('Gold_BatteryWrap', 'DF9E26', .65, .28),
    'copper': material('Copper_Winding', 'AD681F', .68, .44),
    'enamel': material('Brown_EnamelWire', '303439', .3, .4),
    'bare_wire': material('Scraped_ResistanceWire', 'C5BBB0', .8, .26),
    'coil_core': material('Brown_ResistanceCore', '815024', .15, .65),
    'ceramic': material('Ivory_Ceramic', 'F2EFE5', roughness=.72),
    'band_brown': material('Resistor_BrownBand', '603720', roughness=.55),
    'white': material('WarmWhite_Dial', 'F8F6ED', roughness=.8),
    'green': material('Green_TerminalPanel', '4FA76C', roughness=.55),
    'black': material('Black_Print', '151B20', roughness=.75),
    'handle': material('Black_InsulatedGrip', '151A1D', roughness=.72),
    'glass': material('Clear_BulbGlass', 'E4EEEC', roughness=.055, alpha=.095),
    'cover': material('Clear_Polycarbonate', 'EDF2F2', roughness=.08, alpha=.045),
    'brass': material('Brass_Contact', 'C49A43', .85, .42),
    'green_core': material('Green_CeramicResistor', '8C9A5B', roughness=.58),
    'pointer': material('Red_PointerTip', 'D1281F', roughness=.5),
    'tungsten': material('Tungsten_Filament', '6E5947', .6, .5),
}
TEXTURES = OUTPUT.parent / 'textures/equipment'

def textured_material(key, filename, metal=0, roughness=.6):
    mat=material(key,'FFFFFF',metal,roughness)
    shader=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    node=mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(str(TEXTURES/filename),check_existing=True)
    mat.node_tree.links.new(node.outputs['Color'],shader.inputs['Base Color'])
    M[key]=mat

for key,filename in [('ammeter_dial','ammeter_dial.png'),('voltmeter_dial','voltmeter_dial.png'),
    ('galvanometer_dial','galvanometer_dial.png'),('galvanometer_plate','galvanometer_plate.png'),
    ('ammeter_plate','ammeter_plate.png'),('voltmeter_plate','voltmeter_plate.png'),
    ('battery_label','battery_wrap.png'),('resistor_label','resistor_label.png'),('rheostat_label','rheostat_label.png')]:
    textured_material(key,filename)
shader=next(n for n in M['base'].node_tree.nodes if n.type=='BSDF_PRINCIPLED')
for filename, socket in [('abs_normal.png','Normal'),('abs_roughness.png','Roughness')]:
    node=M['base'].node_tree.nodes.new('ShaderNodeTexImage')
    node.image=bpy.data.images.load(str(TEXTURES/filename),check_existing=True)
    node.image.colorspace_settings.name='Non-Color'
    if socket=='Normal':
        normal=M['base'].node_tree.nodes.new('ShaderNodeNormalMap')
        normal.inputs['Strength'].default_value=.22
        M['base'].node_tree.links.new(node.outputs['Color'],normal.inputs['Color'])
        M['base'].node_tree.links.new(normal.outputs['Normal'],shader.inputs[socket])
    else:M['base'].node_tree.links.new(node.outputs['Color'],shader.inputs[socket])

M['led_chip']=material('LED_Emitter','64E897',roughness=.5)
M['fan']=material('Fan_Matte','6A8B95',roughness=.7)

ROOT = None
KIND = ''
TERMINALS = {}
MANIFEST = {}


def empty(name, at=(0, 0, 0), parent=None):
    o = bpy.data.objects.new(KIND + '__' + name, None)
    bpy.context.collection.objects.link(o)
    o.parent = ROOT if parent is None else parent
    o.location = at
    return o


def finish(o, name, mat, parent=None):
    o.name = KIND + '__' + name
    o.data.materials.append(M[mat])
    o.parent = ROOT if parent is None else parent
    return o


def box(name, size, at, mat, bevel=.001, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = finish(bpy.context.object, name, mat, parent)
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        mod = o.modifiers.new('Soft_Edges', 'BEVEL')
        mod.width = bevel
        mod.segments = 3
        bpy.ops.object.modifier_apply(modifier=mod.name)
        mod = o.modifiers.new('Weighted_Normals', 'WEIGHTED_NORMAL')
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return o


def cylinder(name, radius, depth, at, mat, axis='z', parent=None, vertices=64):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=at)
    o = finish(bpy.context.object, name, mat, parent)
    if axis == 'x': o.rotation_euler.y = math.pi/2
    if axis == 'y': o.rotation_euler.x = math.pi/2
    for p in o.data.polygons:
        p.use_smooth = len(p.vertices) == 4
    if mat == 'battery_label':
        uv = o.data.uv_layers.active
        for polygon in o.data.polygons:
            angles = [math.atan2(o.data.vertices[o.data.loops[i].vertex_index].co.y, o.data.vertices[o.data.loops[i].vertex_index].co.x)/math.tau % 1 for i in polygon.loop_indices]
            seam = max(angles)-min(angles) > .5
            for i, angle in zip(polygon.loop_indices, angles):
                z = o.data.vertices[o.data.loops[i].vertex_index].co.z
                uv.data[i].uv = (angle + (1 if seam and angle < .5 else 0), z/depth+.5) if len(polygon.vertices)==4 else (.5,.5)
    return o


def sphere(name, radius, at, mat, scale=(1, 1, 1), parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=radius, location=at)
    o = finish(bpy.context.object, name, mat, parent)
    o.scale = scale
    for p in o.data.polygons: p.use_smooth = True
    return o


def line(name, a, b, radius, mat, parent=None, vertices=8):
    direction = Vector(b) - Vector(a)
    o = cylinder(name, radius, direction.length, (Vector(a)+Vector(b))/2, mat, parent=parent, vertices=vertices)
    o.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
    return o


def text(name, content, at, size=.01, mat='black', plane='front', parent=None):
    bpy.ops.object.text_add(location=at)
    o = bpy.context.object
    o.data.body = content
    o.data.size = size
    o.data.align_x = 'CENTER'
    o.data.align_y = 'CENTER'
    o.data.resolution_u = 4
    if plane == 'front': o.rotation_euler.x = math.pi/2
    finish(o, name, mat, parent)
    bpy.ops.object.convert(target='MESH')
    return bpy.context.object


def tube(name, points, radius, mat, parent=None):
    curve = bpy.data.curves.new(name, 'CURVE')
    curve.dimensions = '3D'
    curve.resolution_u = 1
    curve.bevel_depth = radius
    curve.bevel_resolution = 1
    spline = curve.splines.new('POLY')
    spline.points.add(len(points)-1)
    for p, co in zip(spline.points, points): p.co = (*co, 1)
    o = bpy.data.objects.new(KIND+'__'+name, curve)
    bpy.context.collection.objects.link(o)
    finish(o, name, mat, parent)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target='MESH')
    return bpy.context.object


def winding(name, length, radius, z, turns=40, thickness=.0006, parent=None):
    points = []
    for i in range(turns*12+1):
        t = i/(turns*12)
        angle = t*turns*2*math.pi
        points.append((-length/2+t*length, radius*math.cos(angle), z+radius*math.sin(angle)))
    return tube(name, points, thickness, 'copper', parent)


def ring(name, outer, inner, height, at, mat, parent=None, ribs=0):
    vertices=[]; faces=[]; count=64
    for z,r in [(-height/2,outer),(height/2,outer),(-height/2,inner),(height/2,inner)]:
        for i in range(count):
            angle=i*math.tau/count
            radius=r+(.00035*math.cos(angle*ribs) if ribs and r==outer else 0)
            vertices.append((radius*math.cos(angle),radius*math.sin(angle),z))
    for i in range(count):
        n=(i+1)%count
        faces.extend([(i,n,n+count,i+count),(i+2*count,i+3*count,n+3*count,n+2*count),
            (i+count,n+count,n+3*count,i+3*count),(i,i+2*count,n+2*count,n)])
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vertices,[],faces)
    obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj)
    obj.location=at;finish(obj,name,mat,parent)
    for polygon in mesh.polygons:polygon.use_smooth=True
    return obj


def decal(name, size, at, mat, plane='top', parent=None):
    w,h=size
    if plane=='front':verts=[(-w/2,0,-h/2),(w/2,0,-h/2),(w/2,0,h/2),(-w/2,0,h/2)]
    else:verts=[(-w/2,-h/2,0),(w/2,-h/2,0),(w/2,h/2,0),(-w/2,h/2,0)]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],[(0,1,2,3)])
    uv=mesh.uv_layers.new()
    for loop,co in zip(uv.data,[(0,0),(1,0),(1,1),(0,1)]):loop.uv=co
    obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj)
    obj.location=at;finish(obj,name,mat,parent)
    return obj


def screw(name, at, parent=None, axis='z', radius=.0021):
    cylinder(name+'Head',radius,.0012,at,'silver',axis,parent)
    if axis=='z':a=(at[0]-radius*.6,at[1],at[2]+.00065);b=(at[0]+radius*.6,at[1],at[2]+.00065)
    else:a=(at[0]-radius*.6,at[1]-.00065,at[2]);b=(at[0]+radius*.6,at[1]-.00065,at[2])
    line(name+'Slot',a,b,.00018,'dark',parent)


def terminal(key, at, mat='red', axis='z'):
    node=empty('Terminal_'+key,at)
    node['terminal_key']=key;node['connection_type']='binding_post'
    node['attachment_local']=[0,0,.004]
    cylinder('MetalStem',.003,.007,(0,0,.0035),'brass',parent=node)
    ring('Collar',.0052,.0025,.002,(0,0,.004),'silver',node)
    ring('KnurledCap',.0045,.0023,.013,(0,0,.013),mat,node,ribs=12)
    cylinder('SocketShadow',.0022,.0005,(0,0,.0065),'dark',parent=node)
    if axis in ['x','-x']:node.rotation_euler.y=math.pi/2 if axis=='x' else -math.pi/2
    if axis=='y':node.rotation_euler.x=math.pi/2
    direction=Vector((.004 if axis=='x' else -.004,0,0)) if axis in ['x','-x'] else Vector((0,-.004,0)) if axis=='y' else Vector((0,0,.004))
    point=Vector(at)+direction
    TERMINALS[key]=[round(point.x,6),round(point.z,6),round(-point.y,6)]


def base(w, d, h=.012):
    box('Base', (w, d, h), (0, 0, h/2), 'base', .003)
    for x in [-w*.38, w*.38]:
        for y in [-d*.34, d*.34]:
            cylinder('Foot', min(.004, d*.10), .003, (x, y, .002), 'dark')


def supply(count=2):
    for index in range(count):
        x=(index-(count-1)/2)*.09
        holder=empty('Holder_'+str(index+1),(x,0,0))
        # Open bottom and curved side cradle, rather than a solid tray.
        for y in [-.021,.021]:box('CradleWall',(.079,.005,.018),(0,y,.011),'base',.002,holder)
        for offset in [-.037,.037]:
            box('CradleEnd',(.005,.047,.025),(offset,0,.014),'base',.003,holder)
        for offset in [-.032,.032]:
            box('BottomCrossbar',(.009,.040,.004),(offset,0,.002),'base',.001,holder)
        points=[(-.035+j*.009/100,.005*math.cos(j*math.tau/20),.024+.005*math.sin(j*math.tau/20)) for j in range(101)]
        tube('SpringContact',points,.00055,'silver',holder)
        cylinder('CellContact',.004,.001,(.036,0,.024),'brass','x',holder)
        for offset,mark in [(-.030,'-'),(.030,'+')]:
            text('HolderPolarity',mark,(offset,.021,.0215),.008,'white',plane='top',parent=holder)
        cell=empty('Cell_'+str(index+1),(x+.005,0,0))
        cylinder('DCell',.0165,.061,(0,0,.024),'battery_label','x',cell,vertices=96)
        for offset in [-.030,.030]:cylinder('CellRim',.0168,.001,(offset,0,.024),'silver','x',cell)
        cylinder('NegativeEnd',.0155,.0006,(-.0307,0,.024),'silver','x',cell)
        cylinder('PositiveButton',.0055,.002,(.031,0,.024),'silver','x',cell)
        # Upward-facing, minimal markings stay legible from the classroom camera.
        text('CellVoltage','1.5 V',(0,0,.0408),.007,'white',plane='top',parent=cell)
        for offset,mark in [(-.024,'−'),(.024,'+')]:
            text('CellPolarity',mark,(offset,0,.0408),.009,'white',plane='top',parent=cell)
        # Intermediate holder posts are retained visually; outer ends expose two stable terminals.
        if index:
            cap=empty('IntermediateNegative_'+str(index),(x-.036,-.020,.019))
            ring('IntermediateCap',.0045,.0023,.013,(0,0,.013),'dark',cap,ribs=12)
        if index<count-1:
            cap=empty('IntermediatePositive_'+str(index),(x+.036,-.020,.019))
            ring('IntermediateCap',.0045,.0023,.013,(0,0,.013),'red',cap,ribs=12)
            line('SeriesLink',(x+.036,-.020,.022),(x+.054,-.020,.022),.0012,'brass')
    end=(count-1)*.045+.036
    terminal('negative',(-end,-.020,.019),'dark')
    terminal('positive',(end,-.020,.019))
    for offset,mark in [(-end,'−'),(end,'+')]:
        # On the front wall, clear of the cylindrical cell and terminal cap.
        inward=offset-math.copysign(.011,offset)
        text('SupplyPolarity',mark,(inward,-.024,.012),.012,'white',plane='front')


def bulb():
    base(.09,.035,.009)
    terminal('left',(-.034,0,.010),'red');terminal('right',(.034,0,.010),'dark')
    socket=empty('LampSocket',(0,0,.009))
    ring('SocketBody',.009,.0057,.017,(0,0,.0085),'base',socket)
    ring('BrassThreadLiner',.0061,.0053,.014,(0,0,.010),'brass',socket)
    for x in [-.029,.029]:screw('BaseScrew',(x,-.011,.0095))
    # A removable assembly is preserved for future twist/unscrew interaction.
    lamp=empty('BulbAssembly',(0,0,.018))
    cylinder('ScrewBase',.0053,.010,(0,0,.007),'silver',parent=lamp)
    thread=[(.0057*math.cos(i*math.tau/24),.0057*math.sin(i*math.tau/24),.002+i*.010/120) for i in range(121)]
    tube('HelicalScrewThread',thread,.00045,'silver',lamp)
    cylinder('InsulatedTip',.003,.002,(0,0,.001),'dark',parent=lamp)
    sphere('GlassEnvelope',.0075,(0,0,.024),'glass',(1,1,1.25),lamp)
    cylinder('GlassNeck',.0045,.007,(0,0,.015),'glass',parent=lamp)
    for x in [-.0024,.0024]:line('FilamentSupport',(x,0,.009),(x,0,.024),.00015,'silver',lamp)
    filament=[(-.0028+i*.0056/48,.0004*math.cos(i*math.tau/6),.024+.0004*math.sin(i*math.tau/6)) for i in range(49)]
    tube('Filament',filament,.00009,'tungsten',lamp)


def switch():
    base(.09,.035,.009)
    for x in [-.026,.026]:
        box('BrassContactFoot',(.014,.013,.0015),(x,0,.010),'copper',.0004)
        for y in [-.0017,.0017]:box('KnifeContactJaw',(.005,.0015,.014),(x,y,.017),'copper',.0004)
        screw('ContactScrew',(x,-.009,.011))
    pivot=empty('KnifePivot',(-.026,0,.023))
    box('KnifeBlade',(.060,.0015,.007),(.030,0,0),'copper',.0004,pivot)
    cylinder('BlackGrip',.0038,.015,(.064,0,0),'handle','x',pivot)
    pivot.rotation_euler.y=-math.radians(25)
    cylinder('HingePin',.0025,.015,(-.026,0,.023),'brass','y')
    terminal('left',(-.022,.010,.010),'dark');terminal('right',(.029,.010,.010),'red')


def resistor():
    # Encapsulated axial 10-ohm resistor: brown-black-black-gold (5%).
    for y in [-.013,.013]:box('CaseWall',(.095,.009,.016),(0,y,.009),'base',.002)
    for x in [-.038,.038]:box('CaseEnd',(.023,.022,.016),(x,0,.009),'base',.002)
    box('RecessFloor',(.064,.017,.002),(0,0,.002),'dark',.001)
    cylinder('GreenResistor',.0045,.040,(0,0,.009),'green_core','x')
    for x,mat in [(-.012,'band_brown'),(-.005,'black'),(.002,'black'),(.012,'gold')]:
        cylinder('ColourBand',.00457,.0025,(x,0,.009),mat,'x')
    for x in [-.022,.022]:
        cylinder('ResistorEndCap',.0047,.005,(x,0,.009),'silver','x')
        line('Lead',(x,0,.009),(-.035 if x<0 else .035,0,.011),.0005,'silver')
    terminal('left',(-.036,0,.018),'red');terminal('right',(.036,0,.018),'dark')
    decal('ResistanceLabel',(.055,.008),(0,-.018,.015),'resistor_label',plane='front')


def rheostat():
    # Dimensions follow the annotated merchant photo: 15.2 x 3.5 x 5.5 cm.
    for x in [-.059,.059]:
        box('MountingFoot',(.019,.035,.003),(x,0,.0015),'base',.001)
        ring('MountingHole',.0025,.0015,.0005,(x,-.010,.0033),'silver')
        box('UprightFrame',(.005,.018,.043),(x,0,.023),'base',.002)
        screw('MountBolt',(x,-.008,.004))
    cylinder('Core',.009,.116,(0,0,.023),'ceramic','x')
    # Fine silver-grey enamel winding; the top arc is scraped for the wiper shoe.
    paths={'enamel':[],'bare_wire':[]}
    turns=145;steps=24
    for turn in range(turns):
        for segment in range(steps):
            a=segment*math.tau/steps;b=(segment+1)*math.tau/steps
            pair=[]
            for angle in [a,b]:
                t=(turn+angle/math.tau)/turns
                pair.append((-.045+t*.090,.0095*math.cos(angle),.023+.0095*math.sin(angle)))
            key='bare_wire' if math.pi*.375<=(a+b)/2<=math.pi*.625 else 'enamel'
            paths[key].append(pair)
    for key,pairs in paths.items():
        curve=bpy.data.curves.new(key,'CURVE');curve.dimensions='3D';curve.bevel_depth=.00026;curve.bevel_resolution=1
        for pair in pairs:
            spline=curve.splines.new('POLY');spline.points.add(1)
            for point,co in zip(spline.points,pair):point.co=(*co,1)
        obj=bpy.data.objects.new(key,curve);bpy.context.collection.objects.link(obj);finish(obj,key,key)
        bpy.context.view_layer.objects.active=obj;obj.select_set(True);bpy.ops.object.convert(target='MESH')
    for x in [-.054,.054]:
        cylinder('BrassBand',.010,.004,(x*.889,0,.023),'silver','x')
        terminal('coil_left' if x<0 else 'coil_right',(x,-.008,.023),'red' if x<0 else 'dark','y')
    cylinder('SliderRail',.0022,.126,(0,0,.046),'silver','x')
    for x in [-.059,.059]:cylinder('RailBearing',.004,.008,(x,0,.046),'silver','x')
    terminal('rail_left',(-.057,0,.046),'red','-x');terminal('rail_right',(.057,0,.046),'dark','x')
    slider=empty('Slider',(0,0,.046))
    box('SliderCarriage',(.023,.018,.009),(0,0,.002),'base',.003,slider)
    box('ExposedWiper',(.008,.0012,.020),(0,-.009,-.008),'brass',.0004,slider)
    line('WiperFold',(0,-.009,-.017),(0,0,-.0135),.0008,'brass',slider)
    box('SpringTongue',(.006,.002,.012),(0,0,-.007),'brass',.0005,slider)
    box('ContactShoe',(.006,.006,.001),(0,0,-.0135),'bare_wire',.0002,slider)
    decal('SliderLabel',(.019,.013),(0,0,.0068),'rheostat_label',parent=slider)
    screw('SliderScrew',(0,-.0095,.002),slider,'y')


METER_SCALE=json.loads((OUTPUT/"meter_scale.json").read_text())

def meter(kind):
    base(.095,.13,.010)
    # 20-degree slope, back aligned with the rear edge of the rectangular base.
    back=.065;bottom=.010;top=.094;front=-.020;top_front=front+(top-bottom)*math.tan(math.radians(20))
    verts=[(x,y,z) for x in [-.0475,.0475] for y,z in [(front,bottom),(back,bottom),(back,top),(top_front,top)]]
    mesh=bpy.data.meshes.new('TrapezoidCase');mesh.from_pydata(verts,[],[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
    obj=bpy.data.objects.new('Case',mesh);bpy.context.collection.objects.link(obj)
    case=empty('CaseBody');finish(obj,'Case','base',case)
    bevel=obj.modifiers.new('MouldedCorners','BEVEL');bevel.width=.0008;bevel.segments=3
    bpy.context.view_layer.objects.active=obj;bpy.ops.object.modifier_apply(modifier=bevel.name)
    dial=empty('DialMount',(0,-.022,.015));dial.rotation_euler.x=-math.radians(20)
    box('FaceSeat',(.090,.003,.081),(0,.001,.0395),'base',.001,dial)
    decal('PrintedScale',(METER_SCALE['width'],METER_SCALE['height']),(0,-.001,METER_SCALE['face_center_y']),kind+'_dial','front',dial)
    # Thin chrome rim and transparent cover, no opaque slab over the scale.
    for x in [-.045,.045]:box('BezelSide',(.0015,.002,.082),(x,-.003,.0395),'silver',.0004,dial)
    for z in [-.001,.080]:box('BezelEdge',(.091,.002,.0015),(0,-.003,z),'silver',.0004,dial)
    cover=empty('TransparentCover',(0,0,0),dial)
    decal('CoverGlass',(.089,.080),(0,-.0048,.0395),'cover','front',cover)
    for x in [-.045,.045]:
        for z in [.002,.076]:box('CoverClip',(.0018,.002,.004),(x,-.004,z),'cover',.0004,cover)
    # Classroom reading: nearly coplanar with the printed face (-.001),
    # retaining only enough clearance for the .00021 m needle radius.
    pointer=empty('NeedlePivot',(0,-.00135,METER_SCALE['pivot_y']),dial)
    angle=math.radians(90 if kind=='galvanometer' else METER_SCALE['zero_degrees'])
    line('PointerBody',(0,0,0),(.033*math.cos(angle),0,.033*math.sin(angle)),.00018,'silver',pointer)
    line('RedTip',(.023*math.cos(angle),0,.023*math.sin(angle)),(.041*math.cos(angle),0,.041*math.sin(angle)),.00021,'pointer',pointer)
    cylinder('NeedleHub',.0022,.001,(0,0,0),'brass','y',pointer)
    # Moulded prismatic mechanism window, individual ribs and mechanical zero adjuster.
    box('MechanismBacking',(.025,.0006,.014),(0,-.0022,.010),'silver',.0005,dial)
    for i in range(25):
        box('PrismRib',(.0004,.0012,.013),(-.012+i*.001,-.004,.010),'cover',.0001,dial)
    cylinder('ZeroAdjuster',.0022,.0015,(0,-.0052,.006),'dark','y',dial)
    line('AdjustSlot',(-.0005,-.0061,.0045),(.0005,-.0061,.0075),.00018,'silver',dial)
    for x in [-.037,.037]:screw('FaceScrew',(x,-.004,.012),dial,'y')
    decal('RangePlate',(.087,.032),(0,-.044,.0105),kind+'_plate')
    for key,x,mat in [('common',-.030,'dark'),('low',0,'red'),('high',.030,'red')]:terminal(key,(x,-.038,.011),mat)


def spdt():
    base(.100,.065,.009)
    # The three terminals are collinear; centre C is the knife hinge.
    for key,x,mat in [('one',-.036,'red'),('common',0,'dark'),('two',.036,'red')]:
        box('ContactFoot',(.014,.012,.0015),(x,0,.010),'copper',.0004)
        for dy in [-.002,.002]:box('ContactJaw',(.006,.0015,.014),(x,dy,.017),'copper',.0004)
        terminal(key,(x,.014,.010),mat)
        text('ContactMark',{'common':'C','one':'1','two':'2'}[key],(x,-.014,.0102),.006,'white','top')
    pivot=empty('KnifePivot',(0,0,.023))
    box('KnifeBlade',(.036,.0015,.007),(.018,0,0),'copper',.0004,pivot)
    cylinder('BlackGrip',.0038,.012,(.041,0,0),'handle','x',pivot)
    pivot.rotation_euler.y=-math.pi/2
    cylinder('HingePin',.0025,.014,(0,0,.023),'brass','y')


def led():
    base(.090,.035,.009)
    terminal('left',(-.034,0,.010),'red');terminal('right',(.034,0,.010),'dark')
    for x in [-.0012,.0012]:line('LEDLead',(x,0,.009),(x,0,.021),.00035,'silver')
    cylinder('LEDRim',.0032,.001,(0,0,.020),'glass')
    cylinder('LEDLens',.0027,.004,(0,0,.022),'glass')
    sphere('LEDDome',.0027,(0,0,.024),'glass',(1,1,1))
    box('LEDChip',(.0017,.001,.001),(0,0,.022),'led_chip',.0001)
    text('Anode','+',(-.021,-.006,.0096),.009,'white','top')
    text('Cathode','−',(.021,-.006,.0096),.009,'white','top')


def motor():
    base(.130,.070,.009)
    terminal('left',(-.045,-.020,.010),'red');terminal('right',(-.020,-.020,.010),'dark')
    for x in [-.024,.024]:
        box('BearingStand',(.005,.022,.028),(x,.005,.024),'base',.001)
        cylinder('Bearing',.006,.007,(x,.005,.043),'brass','x')
    cylinder('RotorAxle',.0018,.105,(.010,.005,.043),'silver','x')
    for y,mat in [(-.011,'red'),(.021,'dark')]:
        box('MagnetShoe',(.032,.008,.024),(0,y,.040),mat,.002)
    rotor=empty('Rotor',(0,.005,.043))
    box('LaminatedArmature',(.031,.010,.016),(0,0,0),'silver',.001,rotor)
    for z in [-.007,.007]:
        for turn in range(16):
            x=-.014+turn*.0018
            tube('CopperWinding',[(x,-.005,z-.002),(x,.005,z-.002),(x,.005,z+.002),(x,-.005,z+.002),(x,-.005,z-.002)],.00045,'copper',rotor)
    for x in [-.030,.030]:cylinder('Commutator',.004,.005,(x,.005,.043),'copper','x')
    fan=empty('FanPivot',(.056,.005,.043))
    cylinder('FanHub',.004,.006,(0,0,0),'base','x',fan)
    for index in range(3):
        blade=empty('FanBlade_'+str(index),(0,0,0),fan)
        blade.rotation_euler.x=index*math.tau/3
        shape=box('FanBlade',(.0017,.014,.022),(.001,0,.014),'fan',.003,blade)
        shape.rotation_euler.z=math.radians(18)
    for x in [-.045,.042]:screw('BaseScrew',(x,.025,.010))
    text('MotorLabel','DC MOTOR',(0,-.032,.010),.007,'white','top')



def student_source():
    base(.180,.110,.012)
    box('MetalCase',(.180,.105,.095),(0,0,.057),'ceramic',.003)
    box('FrontPanel',(.174,.002,.084),(0,-.054,.057),'dark',.001)
    for x in [-.072,.072]:
        for z in [.026,.091]: screw('PanelScrew',(x,-.056,z),axis='y')
    terminal('positive',(-.057,-.058,.040),'red','y')
    terminal('negative',(-.027,-.058,.040),'dark','y')
    text('Positive','+',(-.057,-.057,.065),.009,'red')
    text('Negative','-',(-.027,-.057,.065),.009,'white')
    text('StudentSource','STUDENT POWER',(0,-.056,.088),.008,'white')
    knob=empty('VoltageKnob',(.029,-.059,.047))
    cylinder('VoltageKnob',.016,.014,(0,-.005,0),'base','y',knob)
    for k in range(12):
        a=k*math.tau/12
        cylinder('Knurl',.002,.014,(math.sin(a)*.015,-.005,math.cos(a)*.015),'dark','y',knob,vertices=12)
    line('KnobMark',(0,-.014,.007),(0,-.014,.014),.0006,'white',knob)
    text('VoltageRange','VOLTAGE',(.028,-.057,.021),.006,'white')
    for x in [.062,.075]: cylinder('Indicator',.003,.002,(x,-.057,.072),'green','y')
    for x in [-.06,.06]:
        for k in range(8): box('Vent',(.002,.028,.0006),(x+k*.003,0,.105),'dark',0)


def bell():
    cylinder('RoundFoot',.047,.009,(0,0,.006),'base')
    cylinder('Stand',.009,.035,(0,.009,.025),'dark')
    box('Backboard',(.092,.006,.150),(0,.008,.117),'ceramic',.005)
    for key,x,z,mat in [('coil_a',-.033,.177,'red'),('coil_b',.033,.177,'dark'),('contact_a',-.033,.150,'red'),('contact_b',.033,.150,'dark')]:
        terminal(key,(x,-.001,z),mat,'y')
        text('PortLabel',{'coil_a':'A','coil_b':'B','contact_a':'C','contact_b':'D'}[key],(x-.012,-.006,z),.006,'black')
    for z in [.100,.133]:
        cylinder('IronCore',.006,.034,(-.007,-.009,z),'dark','x')
        cylinder('CoilBobbin',.010,.028,(-.007,-.009,z),'copper','x')
        for k in range(24):
            turn=ring('CopperTurns',.0102,.0095,.0006,(-.020+k*.0011,-.009,z),'copper')
            turn.rotation_euler.y=math.pi/2
        for x in [-.024,.010]: cylinder('CoilFlange',.012,.002,(x,-.009,z),'dark','x')
    line('CoilLink',(-.024,-.012,.133),(-.024,-.012,.100),.0007,'copper')
    line('WireA',(-.033,-.008,.177),(-.024,-.012,.133),.0008,'red')
    line('WireB',(.033,-.008,.177),(-.024,-.012,.100),.0008,'dark')
    box('ContactBracket',(.014,.008,.010),(.028,-.009,.153),'brass')
    line('ContactScrew',(.012,-.011,.153),(.035,-.011,.153),.0014,'silver')
    line('ContactLead',(.033,-.008,.150),(.030,-.010,.153),.0007,'dark')
    arm=empty('ArmaturePivot',(.020,-.011,.166))
    box('SpringArmature',(.002,.010,.062),(0,0,-.031),'silver',.0004,arm)
    line('HammerElbow',(0,0,-.060),(.040,0,-.070),.001,'silver',arm)
    line('HammerStem',(.040,0,-.070),(.028,0,-.105),.001,'silver',arm)
    sphere('Hammer',.003,(.028,0,-.105),'brass',parent=arm)
    line('ContactLead',(-.033,-.008,.150),(.020,-.011,.166),.0007,'silver')
    gong=empty('Gong',(0,-.014,.063))
    sphere('GongDome',.032,(0,0,0),'silver',scale=(1,.30,1),parent=gong)
    cylinder('GongBoss',.006,.004,(0,-.011,0),'silver','y',gong)


SPECS = {
    'supply':(.180,.048,.043,supply),
    'supply_1':(.090,.048,.043,lambda:supply(1)),
    'supply_3':(.270,.048,.043,lambda:supply(3)),
    'supply_4':(.360,.048,.043,lambda:supply(4)),
    'bulb':(.090,.035,.053,bulb),
    'switch':(.090,.035,.060,switch),
    'resistor':(.100,.040,.040,resistor),
    'rheostat':(.154,.060,.055,rheostat),
    'ammeter':(.095,.130,.098,lambda:meter('ammeter')),
    'voltmeter':(.095,.130,.098,lambda:meter('voltmeter')),
    'galvanometer':(.098,.130,.100,lambda:meter('galvanometer')),
    'spdt':(.100,.065,.080,spdt),
    'led':(.090,.035,.045,led),
    'motor':(.130,.070,.080,motor),
    'student_source':(.180,.160,.108,student_source),
    'bell':(.128,.100,.197,bell),
}


def descendants(root):
    return [root]+list(root.children_recursive)


def consolidate(root):
    # Merge static geometry by parent/material. Preserve pivots and terminal groups.
    groups={}
    for o in root.children_recursive:
        if o.type=='MESH':
            groups.setdefault((o.parent.name,o.data.materials[0].name),[]).append(o)
    for (parent,mat),objects in groups.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objects:o.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        if len(objects)>1:bpy.ops.object.join()
        objects[0].name=parent+'__'+mat


selected = set(sys.argv[sys.argv.index("--")+1:]) if "--" in sys.argv else set(SPECS)
if selected != set(SPECS):
    MANIFEST=json.loads((OUTPUT/"manifest.json").read_text())

for KIND,(width,depth,height,builder) in SPECS.items():
    if KIND not in selected:
        continue
    ROOT=bpy.data.objects.new(KIND,None)
    bpy.context.collection.objects.link(ROOT)
    ROOT['units']='metres'
    ROOT['reference']='user_product_photographs_2026_10_08'
    TERMINALS={}
    builder()
    consolidate(ROOT)
    objects=descendants(ROOT)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=ROOT
    bpy.context.view_layer.update()
    triangles=0
    for o in objects:
        if o.type=='MESH':
            o.data.calc_loop_triangles()
            triangles+=len(o.data.loop_triangles)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT/(KIND+'.glb')),export_format='GLB',use_selection=True,
        export_yup=True,export_extras=True,export_texcoords=True,export_materials='EXPORT',export_animations=False)
    MANIFEST[KIND]={'footprint':[width,depth],'height':height,'terminals':TERMINALS,
        'triangles':triangles,'mesh_count':sum(o.type=='MESH' for o in objects),
        'moving_parts':[o.name for o in objects if any(s in o.name for s in ['KnifePivot','Slider','NeedlePivot','Rotor','FanPivot','VoltageKnob','ArmaturePivot']) and o.type=='EMPTY']}
    print('MODEL',KIND,MANIFEST[KIND])
    # Arrange editable sources on a gallery grid after local-origin export.
    index=list(SPECS).index(KIND)
    ROOT.location=(index%4*.48,index//4*.32,0)

(OUTPUT/'manifest.json').write_text(json.dumps(MANIFEST,indent=2)+'\n')
source = OUTPUT.parents[1] / 'tools/model_sources'
source.mkdir(parents=True, exist_ok=True)
(source / '.gdignore').touch()
bpy.ops.file.pack_all()
if selected == set(SPECS):
    bpy.ops.wm.save_as_mainfile(filepath=str(source/'equipment_library.blend'))
